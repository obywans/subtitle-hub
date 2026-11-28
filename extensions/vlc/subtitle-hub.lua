--[[
Subtitle Hub for VLC 3.x  (search, download and load subtitles from OpenSubtitles.com)

Works like the VLSub extensions: search by video hash or by name, pick a result, download it,
and it loads in VLC. Network calls use "curl" (Windows 10/11, macOS and most Linux have it),
because VLC 3 Lua cannot send HTTPS requests with headers.
Translation: the button "Translate in Subtitle Hub" opens the web app (local translation).

License: MPL-2.0. Lua 5.1 to 5.5. VLC 4 is not tested.
Install: see docs/vlc.md. Rule for this file: the top level only defines things. It reads no global.
--]]

local VERSION = "0.2.1"
-- Public key of the project owner (anonymous use is allowed on it, daily quota shared by all users).
-- You can replace it in subtitle-hub.conf with a line: apikey=YOUR_KEY
local DEFAULT_KEY = "TdJ4T4soAhlw9QhT8vjYP3z9J2l0RLIO"
local DEFAULT_SITE = "https://obywans.github.io/subtitle-hub/"
local API = "https://api.opensubtitles.com/api/v1"
local USER_AGENT = "SubtitleHub v" .. VERSION
local CHUNK = 65536
local TWO32 = 4294967296

SH = {}

local LANGS = {
  { "en", "English" }, { "es", "Spanish" }, { "fr", "French" }, { "de", "German" }, { "it", "Italian" },
  { "pt-pt", "Portuguese (PT)" }, { "pt-br", "Portuguese (BR)" }, { "ro", "Romanian" }, { "ru", "Russian" },
  { "nl", "Dutch" }, { "pl", "Polish" }, { "tr", "Turkish" }, { "ar", "Arabic" }, { "zh-cn", "Chinese (simplified)" },
  { "ja", "Japanese" }, { "ko", "Korean" }, { "sv", "Swedish" }, { "el", "Greek" }, { "he", "Hebrew" },
  { "hu", "Hungarian" }, { "cs", "Czech" }, { "uk", "Ukrainian" }, { "bg", "Bulgarian" },
}
SH.LANGS = LANGS

-- Text helpers ------------------------------------------------------------------------------

function SH.decode_uri(s)
  return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

function SH.url_encode(s)
  return (s:gsub("[^%w%-_%.~]", function(c) return string.format("%%%02X", c:byte()) end))
end

-- Same as url_encode, but a space becomes "+". The OpenSubtitles API wants this form.
function SH.query_encode(s)
  return (SH.url_encode(s):gsub("%%20", "+"))
end

function SH.uri_to_path(uri)
  if not uri then return nil end
  local p = uri:match("^file://(.*)$")
  if not p then return nil end
  p = SH.decode_uri(p)
  if p:match("^/%a:[/\\]") then p = p:sub(2) end
  return p
end

function SH.split_path(path)
  local dir, file = path:match("^(.*[/\\])([^/\\]*)$")
  if not dir then return "", path end
  return dir, file
end

function SH.strip_ext(name)
  return (name:gsub("%.[^%.]+$", ""))
end

function SH.parent_name(path)
  local dir = SH.split_path(path)
  return dir:match("([^/\\]+)[/\\]$") or ""
end

function SH.join(dir, name)
  if dir:match("[/\\]$") then return dir .. name end
  return dir .. "/" .. name
end

function SH.trim(s)
  return ((s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Remove spaces and quotes (Windows Explorer "Copy as path" adds quotes).
function SH.clean_path(p)
  p = SH.trim(p)
  return (p:gsub('^"(.*)"$', "%1"))
end

-- "The.Show.S01E02.1080p.mkv" -> title "The Show", season 1, episode 2.
function SH.guess(name)
  local base = SH.strip_ext(name):gsub("[%._]+", " ")
  local cut = #base + 1
  local season, episode
  local s, e, a, b = base:find("[Ss](%d%d?)%s?[Ee](%d%d?%d?)")
  if not s then s, e, a, b = base:find("(%d%d?)[xX](%d%d%d?)") end
  if s then season, episode = tonumber(a), tonumber(b); cut = s end
  local ys = base:find("[%(%[ ](19%d%d)[%)%] ]") or base:find("[%(%[ ](20%d%d)[%)%] ]")
  if ys and ys < cut then cut = ys end
  local title = SH.trim((base:sub(1, cut - 1):gsub("[%(%[].*$", "")))
  if title == "" then title = SH.trim(base) end
  return title, season, episode
end

-- JSON ---------------------------------------------------------------------------------------

local function utf8_char(cp)
  if cp < 0x80 then return string.char(cp) end
  if cp < 0x800 then return string.char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64) end
  if cp < 0x10000 then return string.char(0xE0 + math.floor(cp / 4096), 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64) end
  return string.char(0xF0 + math.floor(cp / 262144), 0x80 + math.floor(cp / 4096) % 64, 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
end

-- Small JSON reader. Objects become tables, arrays become tables, null becomes nil. Raises an error on bad input.
function SH.json_decode(s)
  local pos = 1
  local function fail(msg) error("JSON error: " .. msg .. " at " .. pos, 0) end
  local function skip() pos = s:find("[^ \n\r\t]", pos) or (#s + 1) end
  local value
  local ESC = { n = "\n", t = "\t", r = "\r", b = "\b", f = "\f", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }
  local function str()
    pos = pos + 1
    local out = {}
    while true do
      local nxt = s:find('["\\]', pos)
      if not nxt then fail("unterminated string") end
      out[#out + 1] = s:sub(pos, nxt - 1)
      if s:sub(nxt, nxt) == '"' then pos = nxt + 1; break end
      local e = s:sub(nxt + 1, nxt + 1)
      if e == "u" then
        local cp = tonumber(s:sub(nxt + 2, nxt + 5), 16)
        if not cp then fail("bad unicode escape") end
        pos = nxt + 6
        if cp >= 0xD800 and cp <= 0xDBFF and s:sub(pos, pos + 1) == "\\u" then
          local lo = tonumber(s:sub(pos + 2, pos + 5), 16)
          if lo and lo >= 0xDC00 and lo <= 0xDFFF then cp = 0x10000 + (cp - 0xD800) * 1024 + (lo - 0xDC00); pos = pos + 6 end
        end
        out[#out + 1] = utf8_char(cp)
      else
        if not ESC[e] then fail("bad escape") end
        out[#out + 1] = ESC[e]
        pos = nxt + 2
      end
    end
    return table.concat(out)
  end
  function value()
    skip()
    local c = s:sub(pos, pos)
    if c == "{" then
      local t = {}
      pos = pos + 1
      skip()
      if s:sub(pos, pos) == "}" then pos = pos + 1; return t end
      while true do
        skip()
        if s:sub(pos, pos) ~= '"' then fail("key expected") end
        local k = str()
        skip()
        if s:sub(pos, pos) ~= ":" then fail("colon expected") end
        pos = pos + 1
        t[k] = value()
        skip()
        local d = s:sub(pos, pos)
        pos = pos + 1
        if d == "}" then return t end
        if d ~= "," then fail("comma expected") end
      end
    elseif c == "[" then
      local t, n = {}, 0
      pos = pos + 1
      skip()
      if s:sub(pos, pos) == "]" then pos = pos + 1; return t end
      while true do
        n = n + 1
        t[n] = value()
        skip()
        local d = s:sub(pos, pos)
        pos = pos + 1
        if d == "]" then return t end
        if d ~= "," then fail("comma expected") end
      end
    elseif c == '"' then return str()
    elseif s:sub(pos, pos + 3) == "true" then pos = pos + 4; return true
    elseif s:sub(pos, pos + 4) == "false" then pos = pos + 5; return false
    elseif s:sub(pos, pos + 3) == "null" then pos = pos + 4; return nil
    else
      local num = s:match("^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
      if not num or num == "" then fail("unexpected character") end
      pos = pos + #num
      return tonumber(num)
    end
  end
  local v = value()
  return v
end

-- Hash ---------------------------------------------------------------------------------------

-- OpenSubtitles hash: file size + 64-bit little-endian words of the first and last 64 KiB.
-- Lua 5.1 numbers are doubles, so the 64-bit sum is kept as two 32-bit halves.
function SH.moviehash(path)
  local f = io.open(path, "rb")
  if not f then return nil, "cannot open file" end
  local pos = f:seek("end", -CHUNK)
  if not pos then f:close(); return nil, "file too small" end
  local size = pos + CHUNK
  if size < 2 * CHUNK then f:close(); return nil, "file too small" end
  local tail = f:read(CHUNK)
  f:seek("set", 0)
  local head = f:read(CHUNK)
  f:close()
  if not head or not tail or #head < CHUNK or #tail < CHUNK then return nil, "read error" end
  local lo, hi = 0, 0
  local function add(s)
    for i = 1, #s - 7, 8 do
      local a, b, c, d, e, f2, g, h = s:byte(i, i + 7)
      lo = lo + a + b * 256 + c * 65536 + d * 16777216
      hi = hi + e + f2 * 256 + g * 65536 + h * 16777216
    end
  end
  add(head)
  add(tail)
  lo = lo + size % TWO32
  hi = hi + math.floor(size / TWO32)
  hi = (hi + math.floor(lo / TWO32)) % TWO32
  lo = lo % TWO32
  return string.format("%08x%08x", hi, lo), size
end

-- Operating system, commands --------------------------------------------------------------------

local os_cache
function SH.os_name()
  if os_cache then return os_cache end
  if package.config:sub(1, 1) == "\\" then os_cache = "windows"; return os_cache end
  local p = io.popen("uname -s 2>/dev/null")
  local s = p and p:read("*l") or ""
  if p then p:close() end
  os_cache = s:lower():find("darwin") and "darwin" or "linux"
  return os_cache
end

-- Quote one argument for the shell.
function SH.q(s, os_name)
  if os_name == "windows" then return '"' .. (s:gsub('"', '\\"')) .. '"' end
  return "'" .. (s:gsub("'", "'\\''")) .. "'"
end

-- Build the curl command. o: url, key, body_file, out_file, follow, timeout.
function SH.curl_cmd(os_name, o)
  local q = function(s) return SH.q(s, os_name) end
  local a = { os_name == "windows" and "curl.exe" or "curl", "-s", "-S", "--max-time", tostring(o.timeout or 30), "-A", q(USER_AGENT) }
  if o.key then a[#a + 1] = "-H"; a[#a + 1] = q("Api-Key: " .. o.key) end
  a[#a + 1] = "-H"; a[#a + 1] = q("Accept: application/json")
  if o.body_file then
    a[#a + 1] = "-H"; a[#a + 1] = q("Content-Type: application/json")
    a[#a + 1] = "--data-binary"; a[#a + 1] = q("@" .. o.body_file)
  end
  if o.out_file then a[#a + 1] = "--create-dirs"; a[#a + 1] = "-o"; a[#a + 1] = q(o.out_file) end
  if o.follow then a[#a + 1] = "-L" end
  a[#a + 1] = q(o.url)
  return table.concat(a, " ") .. " 2>&1"
end

-- Run a shell command and return its output. On Windows the whole line is wrapped in one more pair of quotes.
function SH.run(cmd, os_name)
  if os_name == "windows" then cmd = '"' .. cmd .. '"' end
  local p = io.popen(cmd, "r")
  if not p then return nil, "cannot start curl" end
  local out = p:read("*a")
  p:close()
  return out
end

-- API ----------------------------------------------------------------------------------------

-- Canonical search URL: parameters in alphabetical order, lower case, spaces as "+". Other forms get HTTP 301.
function SH.search_url(p)
  local items = {}
  local function add(k, v) if v ~= nil and v ~= "" then items[#items + 1] = { k, tostring(v):lower() } end end
  add("episode_number", p.episode)
  add("languages", p.languages)
  add("moviehash", p.hash)
  add("query", p.query)
  add("season_number", p.season)
  table.sort(items, function(a, b) return a[1] < b[1] end)
  local parts = {}
  for _, kv in ipairs(items) do parts[#parts + 1] = kv[1] .. "=" .. SH.query_encode(kv[2]) end
  return API .. "/subtitles" .. (#parts > 0 and ("?" .. table.concat(parts, "&")) or "")
end

local function api_error(out)
  local ok, j = pcall(SH.json_decode, out)
  if ok and type(j) == "table" and j.message then return tostring(j.message) end
  return "Unexpected answer: " .. SH.trim(out):sub(1, 160)
end

-- Search. Returns a list of { id, lang, release, file_id, file_name, downloads, hash_match } or nil, message.
function SH.search(p, key, runner)
  key = key or DEFAULT_KEY
  runner = runner or SH.run
  local os_name = SH.os_name()
  local out = runner(SH.curl_cmd(os_name, { url = SH.search_url(p), key = key }), os_name)
  if not out or out == "" then return nil, "No answer. Is curl installed and are you online?" end
  local ok, j = pcall(SH.json_decode, out)
  if not ok or type(j) ~= "table" or type(j.data) ~= "table" then return nil, api_error(out) end
  local list = {}
  for _, d in ipairs(j.data) do
    local a = d.attributes or {}
    for _, f in ipairs(a.files or {}) do
      list[#list + 1] = { id = d.id, lang = a.language or "?", release = a.release or "", file_id = f.file_id, file_name = f.file_name or "",
        downloads = a.download_count or 0, hash_match = a.moviehash_match and true or false }
    end
  end
  table.sort(list, function(x, y)
    if x.hash_match ~= y.hash_match then return x.hash_match end
    return x.downloads > y.downloads
  end)
  return list
end

function SH.result_label(r)
  local rel = r.release ~= "" and r.release or r.file_name
  if #rel > 70 then rel = rel:sub(1, 67) .. "..." end
  return string.format("%s[%s] %s  (%d dl)", r.hash_match and "* " or "", r.lang, rel, r.downloads)
end

-- Name for the saved file: <video>.<lang>.srt. An existing file is never replaced: a number is added.
function SH.target_name(video_path, lang, exists)
  local dir, file = SH.split_path(video_path)
  local base = SH.strip_ext(file)
  local cand = SH.join(dir, base .. "." .. lang .. ".srt")
  local n = 2
  while exists(cand) and n < 100 do
    cand = SH.join(dir, base .. "." .. lang .. "." .. n .. ".srt")
    n = n + 1
  end
  return cand
end

-- Download one result to target_path. Returns remaining quota text on success, or nil, message.
function SH.download(r, target_path, key, body_file, runner)
  key = key or DEFAULT_KEY
  runner = runner or SH.run
  local os_name = SH.os_name()
  local bf = io.open(body_file, "wb")
  if not bf then return nil, "Cannot write " .. body_file end
  bf:write('{"file_id":' .. tostring(math.floor(r.file_id)) .. ',"sub_format":"srt"}')
  bf:close()
  local out = runner(SH.curl_cmd(os_name, { url = API .. "/download", key = key, body_file = body_file }), os_name)
  os.remove(body_file)
  if not out or out == "" then return nil, "No answer. Is curl installed and are you online?" end
  local ok, j = pcall(SH.json_decode, out)
  if not ok or type(j) ~= "table" or not j.link then return nil, api_error(out) end
  local got = runner(SH.curl_cmd(os_name, { url = j.link, out_file = target_path, follow = true, timeout = 60 }), os_name)
  local f = io.open(target_path, "rb")
  if not f then return nil, "Download failed: " .. SH.trim(got or ""):sub(1, 160) end
  local head = f:read(64) or ""
  f:close()
  if #head == 0 or head:sub(1, 1) == "{" then os.remove(target_path); return nil, "The server did not send a subtitle file." end
  return j.remaining and ("Quota left today: " .. tostring(j.remaining)) or "Downloaded"
end

-- Other helpers ---------------------------------------------------------------------------------

function SH.valid_site(site)
  return type(site) == "string" and site:match("^https?://[%w%-%._~:/%%]+$") ~= nil
end

function SH.build_url(site, p)
  if site:sub(-1) ~= "/" then site = site .. "/" end
  local parts = {}
  for _, k in ipairs({ "name", "hash", "size", "lang", "to", "dir" }) do
    if p[k] and p[k] ~= "" then parts[#parts + 1] = k .. "=" .. SH.url_encode(tostring(p[k])) end
  end
  return site .. "#/vlc?" .. table.concat(parts, "&")
end

function SH.open_command(url, os_name)
  if os_name == "windows" then return 'start "" "' .. url .. '"' end
  local q = "'" .. (url:gsub("'", "'\\''")) .. "'"
  if os_name == "darwin" then return "open " .. q end
  return "xdg-open " .. q .. " >/dev/null 2>&1 &"
end

function SH.folder_command(path, os_name)
  if os_name == "windows" then return 'explorer /select,"' .. path:gsub("/", "\\") .. '"' end
  local function q(s) return "'" .. (s:gsub("'", "'\\''")) .. "'" end
  if os_name == "darwin" then return "open -R " .. q(path) end
  local dir = SH.split_path(path)
  return "xdg-open " .. q(dir ~= "" and dir or ".") .. " >/dev/null 2>&1 &"
end

function SH.split_langs(s)
  local out = {}
  for l in (s or ""):gmatch("[%a%-]+") do out[#out + 1] = l:lower() end
  return out
end

local SUB_EXT = { "srt", "ass", "ssa", "vtt", "sub" }

function SH.is_subtitle_path(p)
  local ext = p:lower():match("%.(%w+)$")
  for _, e in ipairs(SUB_EXT) do if ext == e then return true end end
  return false
end

function SH.downloads_dir(os_name, getenv)
  if os_name == "windows" then
    local u = getenv("USERPROFILE")
    return u and (u .. "\\Downloads") or nil
  end
  local h = getenv("HOME")
  return h and (h .. "/Downloads") or nil
end

-- Look for <video name>.<lang>.<ext> in the given folders (default: the video folder).
function SH.find_subtitle(video_path, langs, exists, dirs)
  local vdir, file = SH.split_path(video_path)
  local base = SH.strip_ext(file)
  dirs = dirs or { vdir }
  for _, dir in ipairs(dirs) do
    for _, lang in ipairs(langs) do
      for _, ext in ipairs(SUB_EXT) do
        local cand = SH.join(dir, base .. "." .. lang .. "." .. ext)
        if exists(cand) then return cand end
      end
    end
  end
  return nil
end

local function file_exists(p)
  local f = io.open(p, "rb")
  if f then f:close() return true end
  return false
end
SH.file_exists = file_exists

-- Settings in the VLC user data folder: key=value lines.
local function conf_path() return vlc.config.userdatadir() .. "/subtitle-hub.conf" end

function SH.load_conf()
  local c = { site = DEFAULT_SITE, lang = "en", to = "", apikey = "" }
  local f = io.open(conf_path(), "r")
  if f then
    for line in f:lines() do
      local k, v = line:match("^(%w+)=(.*)$")
      if k and c[k] ~= nil then c[k] = v end
    end
    f:close()
  end
  return c
end

function SH.save_conf(c)
  local f = io.open(conf_path(), "w")
  if not f then return false end
  f:write("site=" .. c.site .. "\nlang=" .. c.lang .. "\nto=" .. c.to .. "\napikey=" .. c.apikey .. "\n")
  f:close()
  return true
end

-- VLC extension interface ------------------------------------------------------------------

local dlg, w, results, conf = nil, {}, {}, nil

function descriptor()
  return {
    title = "Subtitle Hub",
    version = VERSION,
    author = "Subtitle Hub contributors",
    url = "https://github.com/obywans/subtitle-hub",
    shortdesc = "Subtitle Hub",
    description = "Search, download, load and translate subtitles (OpenSubtitles.com).",
    capabilities = {},
  }
end

local function status(msg) if w.status then w.status:set_text(msg) end if dlg and dlg.update then dlg:update() end end

local function current_video()
  local item = vlc.input and vlc.input.item and vlc.input.item()
  if not item then return nil, "No video is playing." end
  local path = SH.uri_to_path(item:uri())
  if not path then return { name = item:name() or "" }, "This is not a local file. Hash search is off." end
  return { path = path, name = select(2, SH.split_path(path)) }
end

local function api_key() return (conf and conf.apikey ~= "" and conf.apikey) or DEFAULT_KEY end

local function read_ui()
  local c = {
    site = w.site:get_text(), to = w.to:get_text(), apikey = conf.apikey,
    lang = SH.LANGS[tonumber((w.lang:get_value())) or 1][1], -- get_value() returns two values in VLC
  }
  if c.site == "" then c.site = DEFAULT_SITE end
  if not SH.valid_site(c.site) then status("The site address must start with http:// or https:// and have no spaces."); return nil end
  conf = c
  SH.save_conf(c)
  return c
end

local function show_results(list)
  results = list
  w.list:clear()
  for i, r in ipairs(list) do w.list:add_value(SH.result_label(r), i) end
end

local function do_search(by_hash)
  local c = read_ui()
  if not c then return end
  local v, why = current_video()
  local p = { languages = c.lang }
  if by_hash then
    if not v or not v.path then status(why or "This is not a local file."); return end
    local h, size = SH.moviehash(v.path)
    if not h then status("No hash: " .. tostring(size) .. ". Use Search by name."); return end
    p.hash = h
  else
    p.query = SH.trim(w.title:get_text())
    p.season = tonumber(w.season:get_text())
    p.episode = tonumber(w.episode:get_text())
    if p.query == "" then status("Type a title first."); return end
  end
  status("Searching...")
  local list, err = SH.search(p, api_key())
  if not list then show_results({}); status("Search failed: " .. tostring(err)); return end
  show_results(list)
  status(#list == 0 and "No results." or (#list .. " result(s). Pick one and click Download."))
end

local function on_download()
  local v, why = current_video()
  if not v or not v.path then status(why or "This is not a local file."); return end
  local sel = w.list:get_selection()
  local idx
  for k in pairs(sel or {}) do idx = k end
  local r = idx and results[tonumber(idx)]
  if not r then status("Pick a result in the list first."); return end
  local target = SH.target_name(v.path, r.lang, file_exists)
  status("Downloading...")
  local body = vlc.config.userdatadir() .. "/subtitle-hub-body.json"
  local msg, err = SH.download(r, target, api_key(), body)
  if not msg then
    -- The video folder may be read-only. Try the VLC user folder.
    local alt = vlc.config.userdatadir() .. "/subtitle-hub-cache/" .. select(2, SH.split_path(target))
    msg, err = SH.download(r, alt, api_key(), body)
    if msg then target = alt end
  end
  if not msg then status("Download failed: " .. tostring(err)); return end
  vlc.input.add_subtitle(target, true)
  status("Loaded " .. select(2, SH.split_path(target)) .. ". " .. msg)
end

local function on_open_web()
  local c = read_ui()
  if not c then return end
  local v, why = current_video()
  if not v then status(why); return end
  local hash, size
  if v.path then local h, s = SH.moviehash(v.path); if h then hash, size = h, s end end
  local url = SH.build_url(c.site, { name = v.name, hash = hash, size = size, lang = c.lang, to = c.to, dir = v.path and SH.parent_name(v.path) or "" })
  os.execute(SH.open_command(url, SH.os_name()))
  status("Opened Subtitle Hub in your browser.")
end

local function on_folder()
  local v, why = current_video()
  if not v or not v.path then status(why or "This is not a local file."); return end
  os.execute(SH.folder_command(v.path, SH.os_name()))
  status("Opened the video folder.")
end

local function on_load()
  if not read_ui() then return end
  local typed = SH.clean_path(w.path:get_text())
  if typed ~= "" and SH.is_subtitle_path(typed) then
    if not file_exists(typed) then status("File not found: " .. typed); return end
    vlc.input.add_subtitle(typed, true)
    status("Loaded: " .. select(2, SH.split_path(typed)))
    return
  end
  local v, why = current_video()
  if not v or not v.path then status(why or "This is not a local file."); return end
  local langs = {}
  for _, l in ipairs(SH.split_langs(conf.to)) do langs[#langs + 1] = l end
  langs[#langs + 1] = conf.lang
  local dirs
  if typed ~= "" then dirs = { typed }
  else
    dirs = { (SH.split_path(v.path)) }
    local dl = SH.downloads_dir(SH.os_name(), os.getenv)
    if dl then dirs[#dirs + 1] = dl end
  end
  local found = SH.find_subtitle(v.path, langs, file_exists, dirs)
  if not found then status("No subtitle file found in: " .. table.concat(dirs, " ; ") .. ". Type the full path of the file in the box."); return end
  vlc.input.add_subtitle(found, true)
  status("Loaded: " .. found)
end

function activate()
  conf = SH.load_conf()
  dlg = vlc.dialog("Subtitle Hub")
  local v = current_video()
  local title, season, episode = "", nil, nil
  if v and v.name and v.name ~= "" then title, season, episode = SH.guess(v.name) end

  -- Four columns: label, field, label, field. Buttons span two columns so their text fits.
  dlg:add_label("Language", 1, 1, 1, 1)
  w.lang = dlg:add_dropdown(2, 1, 1, 1)
  local first
  for i, l in ipairs(SH.LANGS) do if l[1] == conf.lang then first = i end end
  if first then w.lang:add_value(SH.LANGS[first][2], first) end
  for i, l in ipairs(SH.LANGS) do if i ~= first then w.lang:add_value(l[2], i) end end
  dlg:add_label("Title", 3, 1, 1, 1)
  w.title = dlg:add_text_input(title or "", 4, 1, 1, 1)
  dlg:add_label("Season", 1, 2, 1, 1)
  w.season = dlg:add_text_input(season and tostring(season) or "", 2, 2, 1, 1)
  dlg:add_label("Episode", 3, 2, 1, 1)
  w.episode = dlg:add_text_input(episode and tostring(episode) or "", 4, 2, 1, 1)

  dlg:add_button("Search by hash", function() do_search(true) end, 1, 3, 2, 1)
  dlg:add_button("Search by name", function() do_search(false) end, 3, 3, 2, 1)
  dlg:add_button("Download selected", on_download, 1, 4, 4, 1)
  w.list = dlg:add_list(1, 5, 4, 1)

  dlg:add_label("Subtitle file or folder", 1, 6, 1, 1)
  w.path = dlg:add_text_input("", 2, 6, 3, 1)
  dlg:add_button("Load subtitle", on_load, 1, 7, 2, 1)
  dlg:add_button("Open video folder", on_folder, 3, 7, 2, 1)
  dlg:add_button("Translate in Subtitle Hub", on_open_web, 1, 8, 4, 1)
  dlg:add_label("Translate to", 1, 9, 1, 1)
  w.to = dlg:add_text_input(conf.to, 2, 9, 1, 1)
  dlg:add_label("Site", 3, 9, 1, 1)
  w.site = dlg:add_text_input(conf.site, 4, 9, 1, 1)
  w.status = dlg:add_label("", 1, 10, 4, 1)
  dlg:add_label("Subtitle Hub v" .. VERSION, 1, 11, 4, 1)
  status(v and (select(2, SH.split_path(v.path or v.name or "")) or "") or "No video is playing.")
end

function close() vlc.deactivate() end
function deactivate() end
