--[[
SubtitleHub for VLC 3.x  (search, download and load subtitles from OpenSubtitles.com)

Works like VLSub for OpenSubtitles.com, with several sources in one list: OpenSubtitles.com and Gestdown
(Addic7ed, TV series, no account) and YTS-Subs (movies, no account). Search by video hash (with fallback to the name) or by name (GuessIt),
up to three preferred languages, quality marks, optional login, download behaviors. Network calls use "curl" (Windows 10/11, macOS and most Linux have it),
because VLC 3 Lua cannot send HTTPS requests with headers.
Translation: the button "Translate in SubtitleHub" opens the web app (local translation).

License: MPL-2.0. Lua 5.1 to 5.5. VLC 4 is not tested.
Install: see docs/vlc.md. Rule for this file: the top level only defines things. It reads no global.
--]]

local VERSION = "0.13.6"
-- Public key of the project owner (anonymous use is allowed on it, daily quota shared by all users).
-- You can replace it in subtitle-hub.conf with a line: apikey=YOUR_KEY
local DEFAULT_KEY = "TdJ4T4soAhlw9QhT8vjYP3z9J2l0RLIO"
local DEFAULT_SITE = "https://obywans.github.io/subtitle-hub/"
local API = "https://api.opensubtitles.com/api/v1"
local REPO = "obywans/subtitle-hub"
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

-- Quote a string for JSON output.
function SH.json_str(s)
  return '"' .. (tostring(s):gsub('[%c"\\]', function(c)
    local m = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
    return m[c] or string.format("\\u%04x", c:byte())
  end)) .. '"'
end

-- "es_ES.UTF-8" -> "es", "pt_BR" -> "pt-br". Returns nil if the language is not in the list.
function SH.locale_lang(getenv)
  local raw = getenv("LC_ALL") or getenv("LC_MESSAGES") or getenv("LANG") or ""
  local lang, country = raw:match("^(%a%a)[_%-]?(%a*)")
  if not lang then return nil end
  lang, country = lang:lower(), country:lower()
  local full = lang .. "-" .. country
  for _, l in ipairs(LANGS) do if l[1] == full then return full end end
  for _, l in ipairs(LANGS) do if l[1] == lang then return lang end end
  return nil
end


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
  if o.token then a[#a + 1] = "-H"; a[#a + 1] = q("Authorization: Bearer " .. o.token) end
  a[#a + 1] = "-H"; a[#a + 1] = q("Accept: " .. (o.accept or "application/json"))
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

-- Network without a console window ---------------------------------------------------------------
-- On Windows every program started from Lua (cmd, curl) flashes a console window. So GET requests that need no
-- header go through VLC itself (vlc.stream). Only the OpenSubtitles.com calls (header and POST) still use curl.

local function stream_read(url)
  if not (vlc and vlc.stream) then return nil end
  local s = vlc.stream(url)
  if not s then return nil end
  local parts = {}
  while true do
    local c = s:read(65536)
    if not c or c == 0 or c == "" then break end
    parts[#parts + 1] = c
  end
  return table.concat(parts)
end

-- Make a folder (and its parents). Uses VLC, no program, when it can.
function SH.mkdir_p(path)
  if vlc and vlc.io and vlc.io.mkdir then
    local acc = path:match("^(%a:[/\\])") or (path:sub(1, 1) == "/" and "/" or "")
    for part in path:sub(#acc + 1):gmatch("[^/\\]+") do
      acc = acc .. part
      pcall(vlc.io.mkdir, acc, "0755")
      acc = acc .. "/"
    end
    return
  end
  local os_name = SH.os_name()
  os.execute(os_name == "windows" and ('mkdir "' .. path .. '" 2>nul') or ("mkdir -p " .. SH.q(path, os_name)))
end

-- GET a text or binary body. runner nil: use VLC (no window). runner given (tests, command line): use curl through it.
-- Returns the body, or nil.
function SH.get(url, runner, o)
  o = o or {}
  if not runner and vlc and vlc.stream then return stream_read(url) end
  runner = runner or SH.run
  local os_name = SH.os_name()
  return runner(SH.curl_cmd(os_name, { url = url, accept = o.accept, follow = true, timeout = o.timeout }), os_name)
end

-- GET a file to disk. Same rule as SH.get. Returns true, or nil and a message.
function SH.get_file(url, target, runner, timeout)
  if not runner and vlc and vlc.stream then
    local body = stream_read(url)
    if not body or #body == 0 then return nil, "no data" end
    SH.mkdir_p((SH.split_path(target)))
    local f = io.open(target, "wb")
    if not f then return nil, "cannot write " .. target end
    f:write(body)
    f:close()
    return true
  end
  runner = runner or SH.run
  local os_name = SH.os_name()
  local got = runner(SH.curl_cmd(os_name, { url = url, out_file = target, follow = true, timeout = timeout or 60, accept = "*/*" }), os_name)
  if not SH.file_exists(target) then return nil, SH.trim(got or ""):sub(1, 120) end
  return true
end

-- API ----------------------------------------------------------------------------------------

local session = { base = API, token = nil }
SH.session = session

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
  return session.base .. "/subtitles" .. (#parts > 0 and ("?" .. table.concat(parts, "&")) or "")
end

local function api_error(out)
  local ok, j = pcall(SH.json_decode, out)
  if ok and type(j) == "table" and j.message then return tostring(j.message) end
  return "Unexpected answer: " .. SH.trim(out):sub(1, 160)
end

-- Search. Returns a list of { id, lang, release, file_id, file_name, downloads, hash_match } or nil, message.
function SH.search(p, key, runner, prefs)
  key = key or DEFAULT_KEY
  runner = runner or SH.run
  local os_name = SH.os_name()
  local out = runner(SH.curl_cmd(os_name, { url = SH.search_url(p), key = key, token = session.token }), os_name)
  if not out or out == "" then return nil, "No answer. Is curl installed and are you online?" end
  local ok, j = pcall(SH.json_decode, out)
  if not ok or type(j) ~= "table" or type(j.data) ~= "table" then return nil, api_error(out) end
  local list = {}
  for _, d in ipairs(j.data) do
    local a = d.attributes or {}
    for _, f in ipairs(a.files or {}) do
      list[#list + 1] = { provider = "opensubtitles", id = d.id, lang = a.language or "?", release = a.release or "", file_id = f.file_id, file_name = f.file_name or "",
        downloads = a.download_count or 0, hash_match = a.moviehash_match and true or false,
        trusted = a.from_trusted and true or false, hd = a.hd and true or false, hi = a.hearing_impaired and true or false,
        ai = a.ai_translated and true or false, machine = a.machine_translated and true or false,
        rating = tonumber(a.ratings) or 0 }
    end
  end
  -- Order: language priority first, then exact hash match, then downloads.
  local rank = {}
  for i, code in ipairs(prefs or {}) do rank[code] = rank[code] or i end
  local function r(x) return rank[tostring(x.lang):lower()] or 99 end
  table.sort(list, function(x, y)
    if r(x) ~= r(y) then return r(x) < r(y) end
    if x.hash_match ~= y.hash_match then return x.hash_match end
    return x.downloads > y.downloads
  end)
  return list
end

-- Log in to get a token (higher download quota). Returns true, or nil and a message.
function SH.login(user, pass, key, body_file, runner)
  runner = runner or SH.run
  key = key or DEFAULT_KEY
  local os_name = SH.os_name()
  local bf = io.open(body_file, "wb")
  if not bf then return nil, "Cannot write " .. body_file end
  bf:write('{"username":' .. SH.json_str(user) .. ',"password":' .. SH.json_str(pass) .. "}")
  bf:close()
  local out = runner(SH.curl_cmd(os_name, { url = API .. "/login", key = key, body_file = body_file }), os_name)
  os.remove(body_file)
  if not out or out == "" then return nil, "No answer. Is curl installed and are you online?" end
  local ok, j = pcall(SH.json_decode, out)
  if not ok or type(j) ~= "table" or not j.token then return nil, api_error(out) end
  session.token = j.token
  if j.base_url and j.base_url:match("^[%w%.%-]+$") then session.base = "https://" .. j.base_url .. "/api/v1" end
  return true
end

-- GuessIt (OpenSubtitles utility): title, year, season, episode from a file name. Returns a table or nil.
function SH.guessit(filename, key, runner)
  -- The key goes in the address (this endpoint accepts it), so VLC can ask without a console window.
  local url = API .. "/utilities/guessit?api_key=" .. (key or DEFAULT_KEY) .. "&filename=" .. SH.query_encode(filename)
  local out = SH.get(url, runner)
  if not out or out == "" then return nil end
  local ok, j = pcall(SH.json_decode, out)
  if not ok or type(j) ~= "table" or not j.title then return nil end
  return { title = tostring(j.title), year = tonumber(j.year), season = tonumber(j.season), episode = tonumber(j.episode) }
end

-- Remove formatting tags (<i>, {\an8}) from a subtitle file.
function SH.clean_tags(path)
  local f = io.open(path, "rb")
  if not f then return false end
  local text = f:read("*a")
  f:close()
  text = text:gsub("<[^>]*>", ""):gsub("{\\[^}]*}", "")
  f = io.open(path, "wb")
  if not f then return false end
  f:write(text)
  f:close()
  return true
end

function SH.result_label(r)
  local rel = r.release ~= "" and r.release or r.file_name
  if #rel > 60 then rel = rel:sub(1, 57) .. "..." end
  local marks = {}
  if r.hash_match then marks[#marks + 1] = "*" end
  if r.trusted then marks[#marks + 1] = "T" end
  if r.hd then marks[#marks + 1] = "HD" end
  if r.hi then marks[#marks + 1] = "HI" end
  if r.ai then marks[#marks + 1] = "AI" end
  if r.machine then marks[#marks + 1] = "MT" end
  local rating = (r.rating or 0) > 0 and string.format(", %.1f/10", r.rating) or ""
  local src = r.provider == "gestdown" and "GD" or r.provider == "yts" and "YT" or r.provider == "tsdb" and "TS" or "OS"
  return string.format("%s %s[%s] %s  (%d dl%s)", src, #marks > 0 and (table.concat(marks, " ") .. " ") or "", r.lang, rel, r.downloads, rating)
end

-- Name for the saved file: <video>.<lang>.srt. An existing file is never replaced: a number is added.
function SH.target_name(video_path, lang, exists, langext)
  local dir, file = SH.split_path(video_path)
  local base = SH.strip_ext(file)
  local stem = (langext == false) and base or (base .. "." .. lang)
  local cand = SH.join(dir, stem .. ".srt")
  local n = 2
  while exists(cand) and n < 100 do
    cand = SH.join(dir, stem .. "." .. n .. ".srt")
    n = n + 1
  end
  return cand
end

-- Download one result to target_path. Returns remaining quota text on success, or nil, message.
function SH.os_download(r, target_path, key, body_file, runner)
  key = key or DEFAULT_KEY
  runner = runner or SH.run
  local os_name = SH.os_name()
  local bf = io.open(body_file, "wb")
  if not bf then return nil, "Cannot write " .. body_file end
  bf:write('{"file_id":' .. tostring(math.floor(r.file_id)) .. ',"sub_format":"srt"}')
  bf:close()
  local out = runner(SH.curl_cmd(os_name, { url = session.base .. "/download", key = key, token = session.token, body_file = body_file }), os_name)
  os.remove(body_file)
  if not out or out == "" then return nil, "No answer. Is curl installed and are you online?" end
  local ok, j = pcall(SH.json_decode, out)
  if not ok or type(j) ~= "table" or not j.link then return nil, api_error(out) end
  local got, gerr = SH.get_file(j.link, target_path, runner, 60)
  local f = got and io.open(target_path, "rb")
  if not f then return nil, "Download failed: " .. tostring(gerr) end
  local head = f:read(64) or ""
  f:close()
  if #head == 0 or head:sub(1, 1) == "{" then os.remove(target_path); return nil, "The server did not send a subtitle file." end
  return j.remaining and ("Quota left today: " .. tostring(j.remaining)) or "Downloaded"
end

-- Gestdown: free, no account, TV series only (subtitles of Addic7ed). Language names are English names.
-- Checked against the Gestdown API on 2026-12-22: English, French, Italian, Portuguese (Brazilian),
-- Dutch, Swedish and Hebrew return subtitles with these exact names. The API gives no validity
-- answer for the other names (any string returns an empty list), so they stay as they are. ------
local GD = "https://api.gestdown.info"
local GD_LANG = {
  ["en"] = "English", ["es"] = "Spanish", ["fr"] = "French", ["de"] = "German", ["it"] = "Italian", ["pt-pt"] = "Portuguese",
  ["pt-br"] = "Portuguese (Brazilian)", ["ro"] = "Romanian", ["ru"] = "Russian", ["nl"] = "Dutch", ["pl"] = "Polish",
  ["tr"] = "Turkish", ["ar"] = "Arabic", ["zh-cn"] = "Chinese (Simplified)", ["ja"] = "Japanese", ["ko"] = "Korean",
  ["sv"] = "Swedish", ["el"] = "Greek", ["he"] = "Hebrew", ["hu"] = "Hungarian", ["cs"] = "Czech", ["uk"] = "Ukrainian", ["bg"] = "Bulgarian",
}
SH.GD_LANG = GD_LANG

local function norm_title(s) return (s or ""):lower():gsub("[^%w]+", " "):gsub("^%s+", ""):gsub("%s+$", "") end

-- Search by show name, season and episode. Returns a list (maybe empty) and a note, or nil and a message.
function SH.gd_search(p, prefs, runner)
  if not p.query or p.query == "" then return {}, nil end
  if not p.season and not p.episode then return {}, nil end -- a movie: Gestdown covers series only
  if not p.season or not p.episode then return {}, "Gestdown needs both season and episode." end
  -- File names say "The Office US", Gestdown says "The Office (US)". Try the title, then the title with the
  -- country in brackets, then the title without its last word.
  local candidates = { p.query }
  local with_country = p.query:gsub("%s+(%u%u)$", " (%1)")
  if with_country ~= p.query then candidates[#candidates + 1] = with_country end
  local shorter = p.query:match("^(.+)%s+%S+$")
  if shorter then candidates[#candidates + 1] = shorter end
  local show, last_note
  for _, name in ipairs(candidates) do
    -- VLC's own request gives nothing (no body) for an HTTP 404, so an empty answer means "try the next name".
    local out = SH.get(GD .. "/shows/search/" .. SH.url_encode(name), runner)
    local ok, j = pcall(SH.json_decode, out or "")
    if ok and type(j) == "table" and type(j.shows) == "table" and #j.shows > 0 then
      for _, s in ipairs(j.shows) do if norm_title(s.name) == norm_title(name) then show = s; break end end
      show = show or j.shows[1]
      break
    end
    last_note = (out and out ~= "") and ("Gestdown: " .. SH.trim(out):sub(1, 80)) or "Gestdown: show not found."
  end
  if not show then return {}, last_note or "Gestdown: show not found." end
  local list, note, seen = {}, nil, {}
  for _, code in ipairs(prefs or {}) do
    local name = GD_LANG[code]
    if name and not seen[code] then
      seen[code] = true
      local url = GD .. "/subtitles/get/" .. show.id .. "/" .. math.floor(p.season) .. "/" .. math.floor(p.episode) .. "/" .. SH.url_encode(name)
      local o2 = SH.get(url, runner)
      local ok2, j2 = pcall(SH.json_decode, o2 or "")
      if ok2 and type(j2) == "table" and type(j2.matchingSubtitles) == "table" then
        for _, s in ipairs(j2.matchingSubtitles) do
          list[#list + 1] = { provider = "gestdown", id = s.subtitleId, lang = code, release = s.version or "", file_name = s.version or "",
            downloads = s.downloadCount or 0, hash_match = false, trusted = s.corrected and true or false, hd = s.hd and true or false,
            hi = s.hearingImpaired and true or false, ai = false, machine = false, rating = 0, download_uri = s.downloadUri }
        end
      else
        note = "Gestdown: " .. SH.trim(o2 or ""):sub(1, 60)
      end
    end
  end
  return list, note
end

function SH.gd_download(r, target_path, runner)
  if type(r.download_uri) ~= "string" or r.download_uri:sub(1, 1) ~= "/" then return nil, "No download address." end
  local got, gerr = SH.get_file(GD .. r.download_uri, target_path, runner, 60)
  local f = got and io.open(target_path, "rb")
  if not f then return nil, "Download failed: " .. tostring(gerr) end
  local head = f:read(64) or ""
  f:close()
  if #head == 0 or head:sub(1, 1) == "{" or head:lower():find("too many requests", 1, true) then
    os.remove(target_path)
    return nil, "Gestdown did not send a subtitle file (limit reached?). Try again in a minute."
  end
  return "Downloaded from Gestdown (Addic7ed)"
end

-- YTS-Subs (yts-subs.com): movies, no account. HTML pages and ZIP files, found with Lua patterns. -----------
local YTS = "https://yts-subs.com"
local YTS_LANG = {
  ["en"] = "English", ["es"] = "Spanish", ["fr"] = "French", ["de"] = "German", ["it"] = "Italian", ["pt-pt"] = "Portuguese",
  ["pt-br"] = "Brazilian Portuguese", ["ro"] = "Romanian", ["ru"] = "Russian", ["nl"] = "Dutch", ["pl"] = "Polish",
  ["tr"] = "Turkish", ["ar"] = "Arabic", ["zh-cn"] = "Chinese", ["ko"] = "Korean", ["sv"] = "Swedish", ["el"] = "Greek",
  ["he"] = "Hebrew", ["hu"] = "Hungarian", ["cs"] = "Czech", ["bg"] = "Bulgarian",
}
SH.YTS_LANG = YTS_LANG

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
function SH.b64decode(s)
  s = s:gsub("[^%w%+/=]", "")
  local out, bits, n = {}, 0, 0
  for c in s:gmatch(".") do
    if c == "=" then break end
    local v = B64:find(c, 1, true) - 1
    bits = bits * 64 + v
    n = n + 6
    if n >= 8 then
      n = n - 8
      local p = 2 ^ n
      out[#out + 1] = string.char(math.floor(bits / p))
      bits = bits % p
    end
  end
  return table.concat(out)
end

local function html_get(runner, url)
  return SH.get(url, runner, { accept = "text/html" })
end

-- Search by title. Finds the movie page, then lists its subtitles in the wanted languages.
function SH.yts_search(p, prefs, runner)
  if not p.query or p.query == "" then return {}, "YTS-Subs needs a title." end
  if p.season or p.episode then return {}, nil end -- movies only
  local page = html_get(runner, YTS .. "/search/" .. SH.url_encode(p.query))
  if not page or page == "" then return nil, "YTS-Subs: no answer." end
  -- Pick the movie whose title is the same as the query. Otherwise the first one.
  local want = norm_title(p.query)
  local imdb
  for id, title in page:gmatch('href="/movie%-imdb/(tt%d+)">%s*<div[^>]*>%s*<h3[^>]*>([^<]+)</h3>') do
    imdb = imdb or id
    if norm_title(title) == want then imdb = id; break end
  end
  if not imdb then return {}, "YTS-Subs: movie not found." end
  local movie = html_get(runner, YTS .. "/movie-imdb/" .. imdb)
  if not movie or movie == "" then return nil, "YTS-Subs: no answer." end
  local wanted = {}
  for i, code in ipairs(prefs or {}) do if YTS_LANG[code] then wanted[YTS_LANG[code]:lower()] = code end end
  local list = {}
  for row in movie:gmatch('<tr data%-id="%d+"[^>]*>(.-)</tr>') do
    local lang = row:match('class="sub%-lang">([^<]+)<')
    local slug = row:match('<a href="/subtitles/([^"]+)"')
    local code = lang and wanted[lang:lower()]
    if code and slug then
      local rating = tonumber(row:match('<span class="label[^"]*">(%-?%d+)</span>')) or 0
      local title = row:match('<span class="text%-muted">subtitle</span>%s*([^<]-)%s*</a>') or ""
      local up = row:match('<td class="uploader%-cell">([^<]*)</td>') or ""
      list[#list + 1] = { provider = "yts", id = slug, lang = code, release = title .. (up ~= "" and (" - " .. up) or ""), file_name = slug,
        downloads = 0, hash_match = false, trusted = false, hd = false, hi = false, ai = false, machine = false, rating = rating, slug = slug }
    end
  end
  return list, nil
end

-- ZIP reader in plain Lua (inflate, RFC 1951). No program is started, so no console window opens. ----------------
local function u16(s, p) local a, b = s:byte(p, p + 1); return a + b * 256 end
local function u32(s, p) local a, b, c, d = s:byte(p, p + 3); return a + b * 256 + c * 65536 + d * 16777216 end

local LBASE = { 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258 }
local LEXT = { 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 }
local DBASE = { 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577 }
local DEXT = { 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13 }
local CLORDER = { 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 }

-- Huffman table from code lengths (lengths[1..n] belong to symbols 0..n-1).
local function huff(lengths, n)
  local count = {}
  for len = 0, 15 do count[len] = 0 end
  for i = 1, n do count[lengths[i]] = count[lengths[i]] + 1 end
  local offs = { [1] = 0 }
  for len = 1, 14 do offs[len + 1] = offs[len] + count[len] end
  local symbol = {}
  for i = 1, n do
    local len = lengths[i]
    if len ~= 0 then symbol[offs[len]] = i - 1; offs[len] = offs[len] + 1 end
  end
  return { count = count, symbol = symbol }
end

-- Inflate the raw deflate data in s that starts at byte position pos. Returns the data as a string.
function SH.inflate(s, pos)
  local bitbuf, bitcnt = 0, 0
  local function bits(n)
    while bitcnt < n do
      local b = s:byte(pos)
      if not b then error("inflate: data ends too soon", 0) end
      pos = pos + 1
      bitbuf = bitbuf + b * 2 ^ bitcnt
      bitcnt = bitcnt + 8
    end
    local p = 2 ^ n
    local v = bitbuf % p
    bitbuf = (bitbuf - v) / p
    bitcnt = bitcnt - n
    return v
  end
  local function decode(h)
    local code, first, index = 0, 0, 0
    for len = 1, 15 do
      code = code + bits(1)
      local c = h.count[len]
      if code - c < first then return h.symbol[index + (code - first)] end
      index = index + c
      first = (first + c) * 2
      code = code * 2
    end
    error("inflate: bad code", 0)
  end
  local out, n = {}, 0
  local fixed_l, fixed_d
  local function codes(lcode, dcode)
    while true do
      local sym = decode(lcode)
      if sym < 256 then n = n + 1; out[n] = sym
      elseif sym == 256 then return
      else
        sym = sym - 256
        if sym > 29 then error("inflate: bad length", 0) end
        local len = LBASE[sym] + bits(LEXT[sym])
        local ds = decode(dcode) + 1
        if ds > 30 then error("inflate: bad distance", 0) end
        local dist = DBASE[ds] + bits(DEXT[ds])
        if dist > n then error("inflate: distance too far", 0) end
        for _ = 1, len do n = n + 1; out[n] = out[n - dist] end
      end
    end
  end
  repeat
    local last = bits(1)
    local typ = bits(2)
    if typ == 0 then
      bitbuf, bitcnt = 0, 0
      local len = u16(s, pos)
      pos = pos + 4
      for i = 0, len - 1 do n = n + 1; out[n] = s:byte(pos + i) end
      pos = pos + len
    elseif typ == 1 then
      if not fixed_l then
        local ll = {}
        for i = 1, 288 do ll[i] = (i <= 144 and 8) or (i <= 256 and 9) or (i <= 280 and 7) or 8 end
        local dl = {}
        for i = 1, 30 do dl[i] = 5 end
        fixed_l, fixed_d = huff(ll, 288), huff(dl, 30)
      end
      codes(fixed_l, fixed_d)
    elseif typ == 2 then
      local nlen, ndist, ncode = bits(5) + 257, bits(5) + 1, bits(4) + 4
      local lens = {}
      for i = 1, 19 do lens[i] = 0 end
      for i = 1, ncode do lens[CLORDER[i] + 1] = bits(3) end
      local clcode = huff(lens, 19)
      local all, idx = {}, 0
      while idx < nlen + ndist do
        local sym = decode(clcode)
        if sym < 16 then idx = idx + 1; all[idx] = sym
        else
          local prev, rep = 0, 0
          if sym == 16 then
            if idx == 0 then error("inflate: bad repeat", 0) end
            prev = all[idx]; rep = 3 + bits(2)
          elseif sym == 17 then rep = 3 + bits(3)
          else rep = 11 + bits(7) end
          for _ = 1, rep do idx = idx + 1; all[idx] = prev end
        end
      end
      local ll, dl = {}, {}
      for i = 1, nlen do ll[i] = all[i] end
      for i = 1, ndist do dl[i] = all[nlen + i] end
      codes(huff(ll, nlen), huff(dl, ndist))
    else
      error("inflate: bad block type", 0)
    end
  until last == 1
  local chunks = {}
  local pack = unpack or table.unpack
  for i = 1, n, 4000 do chunks[#chunks + 1] = string.char(pack(out, i, math.min(i + 3999, n))) end
  return table.concat(chunks)
end

-- First .srt file inside a ZIP held in a string. Returns its name and content, or nil and a message.
function SH.zip_first_srt(z)
  local e = nil
  for p = #z - 21, math.max(1, #z - 65557), -1 do
    if z:sub(p, p + 3) == "PK\5\6" then e = p; break end
  end
  if not e then return nil, "Not a ZIP file." end
  local count, p = u16(z, e + 10), u32(z, e + 16) + 1
  for _ = 1, count do
    if z:sub(p, p + 3) ~= "PK\1\2" then break end
    local flags, method, csize = u16(z, p + 8), u16(z, p + 10), u32(z, p + 20)
    local nlen, xlen, clen, loff = u16(z, p + 28), u16(z, p + 30), u16(z, p + 32), u32(z, p + 42) + 1
    local name = z:sub(p + 46, p + 45 + nlen)
    if name:lower():match("%.srt$") and not name:match("^__MACOSX") then
      if flags % 2 == 1 then return nil, "The ZIP is encrypted." end
      local data = loff + 30 + u16(z, loff + 26) + u16(z, loff + 28)
      if method == 0 then return name, z:sub(data, data + csize - 1) end
      if method == 8 then
        local ok, res = pcall(SH.inflate, z, data)
        if not ok then return nil, tostring(res) end
        return name, res
      end
      return nil, "ZIP method " .. method .. " is not supported."
    end
    p = p + 46 + nlen + xlen + clen
  end
  return nil, "No .srt file in the ZIP."
end

function SH.yts_download(r, target_path, runner)
  local page = html_get(runner, YTS .. "/subtitles/" .. r.slug)
  local b64 = page and page:match('data%-link="([^"]+)"')
  local url = b64 and SH.b64decode(b64)
  -- Only a ZIP on the site's own download host.
  if not url or not url:match("^https://[%w%.%-]*yts%-subs%.com/[%w%./%-_]+%.zip$") then return nil, "YTS-Subs: no download link found." end
  local zip = SH.get(url, runner, { accept = "*/*", timeout = 60 })
  if not zip or #zip == 0 then return nil, "YTS-Subs: the download gave no data." end
  local _, srt = SH.zip_first_srt(zip)
  if not _ then return nil, "YTS-Subs: " .. tostring(srt) end
  local f = io.open(target_path, "wb")
  if not f then return nil, "Cannot write " .. target_path end
  f:write(srt)
  f:close()
  return "Downloaded from YTS-Subs"
end

-- The Subtitle DB (thesubtitledb.org): movies and series, no account, public API with no key (docs: its /developer/api page). ---
-- Anonymous limit: 1,000 downloads an hour. Searches do not count. No search by video hash.
local TS = "https://api.thesubtitledb.org"
local TS_LANG = { ["pt-pt"] = "pt", ["pt-br"] = "pb", ["zh-cn"] = "zh" } -- the other codes are the same
local TS_BACK = { pt = "pt-pt", pb = "pt-br", zh = "zh-cn" }

function SH.ts_search(p, prefs, runner)
  if not p.query or p.query == "" or p.hash then return {}, nil end
  local langs, seen = {}, {}
  for _, code in ipairs(prefs or {}) do
    local c = TS_LANG[code] or code
    if not seen[c] then seen[c] = true; langs[#langs + 1] = c end
  end
  if #langs == 0 then return {}, nil end
  local q = p.query
  local kind = ""
  if p.season and p.episode then
    q = string.format("%s S%02dE%02d", p.query, math.floor(p.season), math.floor(p.episode))
    kind = "&type=tv"
  end
  local url = TS .. "/v1/by-title?q=" .. SH.url_encode(q) .. kind .. "&lang=" .. table.concat(langs, ",") .. "&format=srt&limit=50"
  local out = SH.get(url, runner)
  local ok, j = pcall(SH.json_decode, out or "")
  if not ok or type(j) ~= "table" or type(j.subtitles) ~= "table" or type(j.subtitles.items) ~= "table" then
    return {}, (out and out ~= "") and ("The Subtitle DB: " .. SH.trim(out):sub(1, 60)) or "The Subtitle DB: title not found."
  end
  local list = {}
  for _, s in ipairs(j.subtitles.items) do
    if type(s.id) == "number" and s.format == "srt" then
      local rel = s.release_name
      if type(rel) ~= "string" then rel = "" end
      list[#list + 1] = { provider = "tsdb", id = math.floor(s.id), lang = TS_BACK[s.language] or s.language, release = SH.trim(rel), file_name = SH.trim(rel),
        downloads = tonumber(s.downloads) or 0, hash_match = false, trusted = false, hd = false, hi = s.hearing_impaired and true or false,
        ai = s.ai_transcribed and true or false, machine = false, rating = 0 }
    end
  end
  return list, nil
end

function SH.ts_download(r, target_path, runner)
  if type(r.id) ~= "number" then return nil, "No download address." end
  local got, gerr = SH.get_file(TS .. "/get/" .. string.format("%d", r.id), target_path, runner, 60)
  local f = got and io.open(target_path, "rb")
  if not f then return nil, "Download failed: " .. tostring(gerr) end
  local head = f:read(64) or ""
  f:close()
  if #head == 0 or head:sub(1, 1) == "{" or head:lower():find("<html", 1, true) then
    os.remove(target_path)
    return nil, "The Subtitle DB did not send a subtitle file (limit reached?). Try again later."
  end
  return "Downloaded from The Subtitle DB"
end

-- One list from all enabled sources. sources: { opensubtitles = bool, gestdown = bool }.
-- Hash search uses OpenSubtitles only (the others have no hash). Returns list, notes.
function SH.search_all(p, o)
  o = o or {}
  local sources = o.sources or { opensubtitles = true, gestdown = true, yts = true, tsdb = true }
  local list, notes = {}, {}
  if sources.opensubtitles ~= false then
    local l, err = SH.search(p, o.key, o.runner, o.prefs)
    if l then for _, x in ipairs(l) do list[#list + 1] = x end else notes[#notes + 1] = "OpenSubtitles: " .. tostring(err) end
  end
  if sources.gestdown ~= false and not p.hash then
    local l, note = SH.gd_search(p, o.prefs, o.runner)
    if l then for _, x in ipairs(l) do list[#list + 1] = x end end
    if note then notes[#notes + 1] = note end
  end
  if sources.yts ~= false and not p.hash then
    local l, note = SH.yts_search(p, o.prefs, o.runner)
    if l then for _, x in ipairs(l) do list[#list + 1] = x end end
    if note then notes[#notes + 1] = note end
  end
  if sources.tsdb ~= false and not p.hash then
    local l, note = SH.ts_search(p, o.prefs, o.runner)
    if l then for _, x in ipairs(l) do list[#list + 1] = x end end
    if note then notes[#notes + 1] = note end
  end
  local rank = {}
  for i, code in ipairs(o.prefs or {}) do rank[code] = rank[code] or i end
  local function rk(x) return rank[tostring(x.lang):lower()] or 99 end
  table.sort(list, function(x, y)
    if rk(x) ~= rk(y) then return rk(x) < rk(y) end
    if x.hash_match ~= y.hash_match then return x.hash_match end
    return x.downloads > y.downloads
  end)
  return list, notes
end

-- Download from the source of the result.
function SH.download(r, target_path, key, body_file, runner)
  if r.provider == "gestdown" then return SH.gd_download(r, target_path, runner) end
  if r.provider == "yts" then return SH.yts_download(r, target_path, runner) end
  if r.provider == "tsdb" then return SH.ts_download(r, target_path, runner) end
  return SH.os_download(r, target_path, key, body_file, runner)
end

-- Self update --------------------------------------------------------------------------------
-- On start the extension asks GitHub for the latest release. If it is newer, a window offers to install it.
-- The user clicks "Update now"; nothing is installed without that click.

-- True if version a is newer than version b ("0.10.0" > "0.9.2").
function SH.version_newer(a, b)
  local function parts(v)
    local t = {}
    for n in tostring(v):gmatch("%d+") do t[#t + 1] = tonumber(n) end
    return t
  end
  local pa, pb = parts(a), parts(b)
  for i = 1, math.max(#pa, #pb) do
    local x, y = pa[i] or 0, pb[i] or 0
    if x ~= y then return x > y end
  end
  return false
end

-- Returns { version = "0.5.3", tag = "v0.5.3", url = release page } if a newer release exists, else nil. Second value: message on error.
function SH.check_update(runner, current)
  current = current or VERSION
  local out = SH.get("https://api.github.com/repos/" .. REPO .. "/releases/latest", runner, { timeout = 5 })
  if not out or out == "" then return nil, "no answer" end
  local ok, j = pcall(SH.json_decode, out)
  if not ok or type(j) ~= "table" or type(j.tag_name) ~= "string" then return nil, "no release information" end
  local ver = j.tag_name:match("^v?(%d+%.%d+%.%d+)$")
  if not ver then return nil, "unexpected tag" end
  if not SH.version_newer(ver, current) then return nil end
  return { version = ver, tag = j.tag_name, url = j.html_url or ("https://github.com/" .. REPO .. "/releases") }
end

-- Where this extension file lives: the VLC user folder.
function SH.self_path()
  -- The chunk name of a function from this file is "@<path of the script>": the folder VLC really loaded it from.
  local info = debug and debug.getinfo and debug.getinfo(SH.self_path, "S")
  local src = info and info.source
  if src and src:sub(1, 1) == "@" and SH.file_exists(src:sub(2)) then return src:sub(2) end
  return vlc.config.userdatadir() .. "/lua/extensions/subtitle-hub.lua"
end

-- Close VLC and open it again (after an update). Returns true if a restart was started, or nil and a message.
-- Windows: a small .bat waits, starts vlc.exe, and then VLC is closed. macOS and Linux: a shell job waits and starts VLC.
-- Not tested on Windows and Linux yet.
function SH.restart_vlc(os_name, datadir, userdir)
  os_name = os_name or SH.os_name()
  if os_name == "windows" then
    local exe = datadir .. "\\vlc.exe"
    if not SH.file_exists(exe) then return nil, "vlc.exe not found" end
    local bat = userdir .. "\\subtitle-hub-restart.bat"
    local f = io.open(bat, "wb")
    if not f then return nil, "cannot write " .. bat end
    f:write('@echo off\r\nping -n 4 127.0.0.1 >nul\r\nstart "" "' .. exe .. '"\r\ndel "%~f0"\r\n')
    f:close()
    os.execute('start "" /B "' .. bat .. '" & taskkill /F /IM vlc.exe >nul 2>&1')
    return true
  end
  if os_name == "darwin" then
    os.execute("sh -c '(sleep 2; open -a VLC) >/dev/null 2>&1 &'; osascript -e 'tell application \"VLC\" to quit' >/dev/null 2>&1")
    return true
  end
  os.execute("sh -c '(sleep 2; nohup vlc >/dev/null 2>&1 &) >/dev/null 2>&1 &'; pkill -x vlc >/dev/null 2>&1")
  return true
end

-- Download the file of a release, check it, keep a backup of the old file, and replace it.
-- Checks: it compiles, it has descriptor(), and its VERSION is the one we asked for.
function SH.install_update(info, path, tmp_file, runner)
  if not info.tag:match("^v%d+%.%d+%.%d+$") then return nil, "Bad version tag." end
  local url = "https://raw.githubusercontent.com/" .. REPO .. "/" .. info.tag .. "/extensions/vlc/subtitle-hub.lua"
  os.remove(tmp_file)
  local got, gerr = SH.get_file(url, tmp_file, runner, 30)
  local f = got and io.open(tmp_file, "rb")
  if not f then return nil, "Download failed: " .. tostring(gerr) end
  local text = f:read("*a")
  f:close()
  os.remove(tmp_file)
  if #text < 5000 or not text:find("function descriptor()", 1, true) then return nil, "The downloaded file is not the extension." end
  if text:match('local VERSION = "([%d%.]+)"') ~= info.version then return nil, "The downloaded file has another version." end
  local compile = loadstring or load
  local fn, err = compile(text)
  if not fn then return nil, "The downloaded file has an error: " .. tostring(err):sub(1, 100) end
  local old = io.open(path, "rb")
  if old then
    local data = old:read("*a")
    old:close()
    local bak = io.open(path .. ".bak", "wb")
    if bak then bak:write(data); bak:close() end
  end
  local out = io.open(path, "wb")
  if not out then return nil, "Cannot write " .. path .. " (is VLC installed for all users? Use the install command)." end
  out:write(text)
  out:close()
  return true
end

-- Other helpers ---------------------------------------------------------------------------------

function SH.valid_site(site)
  return type(site) == "string" and site:match("^https?://[%w%-%._~:/%%]+$") ~= nil
end

function SH.build_url(site, p)
  if site:sub(-1) ~= "/" then site = site .. "/" end
  local parts = {}
  for _, k in ipairs({ "name", "hash", "size", "lang", "to", "dir", "sub" }) do
    if p[k] and p[k] ~= "" then parts[#parts + 1] = k .. "=" .. SH.url_encode(tostring(p[k])) end
  end
  return site .. "#/vlc?" .. table.concat(parts, "&")
end

-- Pick the subtitle file next to the video that the web app should translate: it starts with the video name,
-- English first, never one that is already in the target language. names: the list of the folder. Returns a name or nil.
function SH.pick_sub(names, base, to)
  local best, best_score = nil, 0
  for _, n in ipairs(names or {}) do
    if type(n) == "string" and n:sub(1, #base + 1) == base .. "." and SH.is_subtitle_path(n) then -- "Movie 2.srt" is another movie
      local low = n:lower()
      local score = 2
      if low:find("%.en%.") then score = 3 end
      if to and to ~= "" and low:find("%." .. to:lower() .. "%.") then score = 0 end
      if score > best_score then best, best_score = n, score end
    end
  end
  return best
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

-- Settings in the VLC user data folder: key=value lines. ------------------------------------------------
local CONF_DEFAULTS = {
  site = DEFAULT_SITE, lang = "en", lang2 = "", lang3 = "", to = "", apikey = "", username = "", password = "",
  behavior = "save_load", langext = "yes", removetags = "no", source_os = "yes", source_gd = "yes", source_yts = "yes", source_ts = "yes", autoupdate = "yes", updfail = "0", ui = "auto", skin = "obiwan",
}
local CONF_KEYS = { "site", "lang", "lang2", "lang3", "to", "apikey", "username", "password", "behavior", "langext", "removetags", "source_os", "source_gd", "source_yts", "source_ts", "autoupdate", "updfail", "ui", "skin" }
SH.CONF_KEYS = CONF_KEYS

local function conf_path() return vlc.config.userdatadir() .. "/subtitle-hub.conf" end

function SH.load_conf()
  local c = {}
  for k, v in pairs(CONF_DEFAULTS) do c[k] = v end
  local f = io.open(conf_path(), "r")
  if f then
    for line in f:lines() do
      local k, v = line:match("^([%w_]+)=(.*)$") -- keys like source_os have an underscore
      if k and c[k] ~= nil then c[k] = v end
    end
    f:close()
  else
    -- First run: take the language of the system for the primary language, English as the second.
    local loc = SH.locale_lang(os.getenv)
    if loc then
      c.lang = loc
      if loc ~= "en" then c.lang2 = "en" end
    end
  end
  return c
end

function SH.save_conf(c)
  local f = io.open(conf_path(), "w")
  if not f then return false end
  for _, k in ipairs(CONF_KEYS) do f:write(k .. "=" .. tostring(c[k] or "") .. "\n") end
  f:close()
  -- The file can hold a password: make it private on macOS and Linux.
  if package.config:sub(1, 1) == "/" then os.execute("chmod 600 " .. SH.q(conf_path(), "unix")) end
  return true
end

-- Interface languages: English (the text in the code), Spanish and Romanian. -------------------------------
local TR = {
  es = {
    ["Language"] = "Idioma", ["Lang 2"] = "Idioma 2", ["Lang 3"] = "Idioma 3", ["Title"] = "Título", ["Season"] = "Temporada", ["Episode"] = "Episodio",
    ["Search by hash"] = "Buscar por hash", ["Search by name"] = "Buscar por nombre", ["Download selected"] = "Descargar seleccionado",
    ["OS OpenSubtitles  GD Gestdown  YT YTS-Subs  TS Subtitle DB  * hash  T trusted"] = "OS OpenSubtitles  GD Gestdown  YT YTS-Subs  TS Subtitle DB  * hash  T fiable",
    ["Subtitle file or folder"] = "Archivo o carpeta de subtítulos", ["Load subtitle"] = "Cargar subtítulo", ["Open video folder"] = "Abrir carpeta del vídeo",
    ["Translate in SubtitleHub"] = "Traducir en SubtitleHub", ["Settings"] = "Ajustes", ["Translate to"] = "Traducir a", ["Site"] = "Sitio",
    [" - free and open, no sign-up, no ads"] = " - libre y gratuito, sin registro, sin publicidad",
    ["SubtitleHub - Settings"] = "SubtitleHub - Ajustes", ["API key (optional)"] = "Clave de API (opcional)", ["OpenSubtitles.com user"] = "Usuario de OpenSubtitles.com",
    ["Password"] = "Contraseña", ["Download"] = "Descarga", ["Language code in file name"] = "Código de idioma en el nombre del archivo",
    ["Remove tags (italics...)"] = "Quitar etiquetas (cursiva...)", ["Source: OpenSubtitles.com"] = "Fuente: OpenSubtitles.com",
    ["Source: Gestdown (TV, no account)"] = "Fuente: Gestdown (series, sin cuenta)", ["Source: YTS-Subs (movies, no account)"] = "Fuente: YTS-Subs (películas, sin cuenta)", ["Source: The Subtitle DB (movies, TV, no account)"] = "Fuente: The Subtitle DB (películas, series, sin cuenta)",
    ["Check for updates at start"] = "Buscar actualizaciones al iniciar", ["Interface language"] = "Idioma de la interfaz", ["Save"] = "Guardar", ["Back"] = "Volver",
    ["Login is optional (more quota). SubtitleHub V"] = "El inicio de sesión es opcional (más cuota). SubtitleHub V",
    ["Save and load"] = "Guardar y cargar", ["Load only"] = "Solo cargar", ["Save only"] = "Solo guardar", ["Yes"] = "Sí", ["No"] = "No", ["(none)"] = "(ninguno)", ["Auto"] = "Automático",
    ["SubtitleHub update"] = "Actualización de SubtitleHub", ["New version: SubtitleHub V"] = "Versión nueva: SubtitleHub V", ["You have: V"] = "Tienes: V",
    ["obywans — in honour of the master, Obi-Wan Kenobi. Hello there!"] = "obywans — en honor al maestro Obi-Wan Kenobi. Hello there!",
    ["May the Force be with you."] = "Que la Fuerza te acompañe.", ["I have a bad feeling about this. "] = "Tengo un mal presentimiento sobre esto. ", ["These aren't the droids you're looking for."] = "Estos no son los droides que buscáis.", ["A new hope!"] = "¡Una nueva esperanza!", [" The Force is strong with this one."] = " La Fuerza es fuerte en este.",
    ["Skin"] = "Skin", ["Classic"] = "Clásico", ["Star Wars"] = "Star Wars", ["Obi-Wan Kenobi (dedication)"] = "Obi-Wan Kenobi (dedicatoria)",
    ["The Force will be with you. Always."] = "La Fuerza estará contigo. Siempre.", ["Dedicated to the master, Obi-Wan Kenobi. Hello there!"] = "Dedicado al maestro Obi-Wan Kenobi. Hello there!",
    ["Test login"] = "Probar usuario y contraseña", ["Check for updates now"] = "Buscar actualización ahora", ["Type user and password first."] = "Escribe primero usuario y contraseña.", ["Testing..."] = "Probando...", ["Login OK. The user and password are valid."] = "Acceso correcto. El usuario y la contraseña son válidos.", ["Login failed: "] = "Falló el acceso: ", ["Could not check for updates: "] = "No se pudo buscar actualizaciones: ", ["You have the latest version: V"] = "Tienes la última versión: V",
    ["Update now"] = "Actualizar ahora", ["Update and restart VLC"] = "Actualizar y reiniciar VLC", ["Restarting VLC..."] = "Reiniciando VLC...", ["Could not restart VLC. Close and reopen it."] = "No se pudo reiniciar VLC. Ciérralo y ábrelo de nuevo.", ["Later"] = "Más tarde", ["Installing..."] = "Instalando...", ["Updated to V"] = "Actualizado a V",
    ["Close and reopen SubtitleHub."] = "Cierra y vuelve a abrir SubtitleHub.", ["Update failed."] = "Falló la actualización.", ["A backup (.bak) is kept."] = "Se guarda una copia de seguridad (.bak).",
    ["No video is playing."] = "No hay ningún vídeo en reproducción.", ["This is not a local file. Hash search is off."] = "No es un archivo local. La búsqueda por hash no está disponible.",
    ["This is not a local file."] = "No es un archivo local.", ["The site address must start with http:// or https:// and have no spaces."] = "La dirección del sitio debe empezar por http:// o https:// y no tener espacios.",
    ["No hash: "] = "Sin hash: ", [". Use Search by name."] = ". Usa Buscar por nombre.", ["Searching by hash..."] = "Buscando por hash...", ["Searching by name..."] = "Buscando por nombre...",
    ["Search failed: "] = "Falló la búsqueda: ", [" result(s) by hash. Pick one and click Download."] = " resultado(s) por hash. Elige uno y pulsa Descargar.",
    ["No result by hash. Searching by name..."] = "Sin resultado por hash. Buscando por nombre...", ["Type a title first."] = "Escribe primero un título.", ["No results."] = "Sin resultados.",
    [" result(s). Pick one and click Download."] = " resultado(s). Elige uno y pulsa Descargar.", ["Pick a result in the list first."] = "Elige primero un resultado de la lista.",
    ["Downloading..."] = "Descargando...", ["Download failed: "] = "Falló la descarga: ", ["Saved "] = "Guardado ", ["Loaded "] = "Cargado ", ["Loaded: "] = "Cargado: ",
    ["Opened SubtitleHub in your browser."] = "SubtitleHub abierto en tu navegador.", ["Opened the video folder."] = "Carpeta del vídeo abierta.", ["File not found: "] = "Archivo no encontrado: ",
    ["No subtitle file found in: "] = "No hay archivo de subtítulos en: ", [". Type the full path of the file in the box."] = ". Escribe la ruta completa del archivo en la caja.",
    ["Login failed ("] = "Falló el inicio de sesión (", ["). Using anonymous access."] = "). Se usa el acceso anónimo.", ["Settings saved."] = "Ajustes guardados.",
    ["English"] = "Inglés", ["Spanish"] = "Español", ["French"] = "Francés", ["German"] = "Alemán", ["Italian"] = "Italiano", ["Portuguese (PT)"] = "Portugués (PT)", ["Portuguese (BR)"] = "Portugués (BR)",
    ["Romanian"] = "Rumano", ["Russian"] = "Ruso", ["Dutch"] = "Neerlandés", ["Polish"] = "Polaco", ["Turkish"] = "Turco", ["Arabic"] = "Árabe", ["Chinese (simplified)"] = "Chino (simplificado)",
    ["Japanese"] = "Japonés", ["Korean"] = "Coreano", ["Swedish"] = "Sueco", ["Greek"] = "Griego", ["Hebrew"] = "Hebreo", ["Hungarian"] = "Húngaro", ["Czech"] = "Checo", ["Ukrainian"] = "Ucraniano", ["Bulgarian"] = "Búlgaro",
  },
  ro = {
    ["Language"] = "Limbă", ["Lang 2"] = "Limbă 2", ["Lang 3"] = "Limbă 3", ["Title"] = "Titlu", ["Season"] = "Sezon", ["Episode"] = "Episod",
    ["Search by hash"] = "Caută după hash", ["Search by name"] = "Caută după nume", ["Download selected"] = "Descarcă selecția",
    ["OS OpenSubtitles  GD Gestdown  YT YTS-Subs  TS Subtitle DB  * hash  T trusted"] = "OS OpenSubtitles  GD Gestdown  YT YTS-Subs  TS Subtitle DB  * hash  T de încredere",
    ["Subtitle file or folder"] = "Fișier sau folder de subtitrare", ["Load subtitle"] = "Încarcă subtitrarea", ["Open video folder"] = "Deschide folderul videoclipului",
    ["Translate in SubtitleHub"] = "Tradu în SubtitleHub", ["Settings"] = "Setări", ["Translate to"] = "Tradu în", ["Site"] = "Site",
    [" - free and open, no sign-up, no ads"] = " - liber și gratuit, fără înregistrare, fără reclame",
    ["SubtitleHub - Settings"] = "SubtitleHub - Setări", ["API key (optional)"] = "Cheie API (opțional)", ["OpenSubtitles.com user"] = "Utilizator OpenSubtitles.com",
    ["Password"] = "Parolă", ["Download"] = "Descărcare", ["Language code in file name"] = "Cod de limbă în numele fișierului",
    ["Remove tags (italics...)"] = "Elimină etichetele (italice...)", ["Source: OpenSubtitles.com"] = "Sursă: OpenSubtitles.com",
    ["Source: Gestdown (TV, no account)"] = "Sursă: Gestdown (seriale, fără cont)", ["Source: YTS-Subs (movies, no account)"] = "Sursă: YTS-Subs (filme, fără cont)", ["Source: The Subtitle DB (movies, TV, no account)"] = "Sursă: The Subtitle DB (filme, seriale, fără cont)",
    ["Check for updates at start"] = "Verifică actualizări la pornire", ["Interface language"] = "Limba interfeței", ["Save"] = "Salvează", ["Back"] = "Înapoi",
    ["Login is optional (more quota). SubtitleHub V"] = "Autentificarea este opțională (cotă mai mare). SubtitleHub V",
    ["Save and load"] = "Salvează și încarcă", ["Load only"] = "Doar încarcă", ["Save only"] = "Doar salvează", ["Yes"] = "Da", ["No"] = "Nu", ["(none)"] = "(niciunul)", ["Auto"] = "Automat",
    ["SubtitleHub update"] = "Actualizare SubtitleHub", ["New version: SubtitleHub V"] = "Versiune nouă: SubtitleHub V", ["You have: V"] = "Ai: V",
    ["obywans — in honour of the master, Obi-Wan Kenobi. Hello there!"] = "obywans — în cinstea maestrului Obi-Wan Kenobi. Hello there!",
    ["May the Force be with you."] = "Fie ca Forța să fie cu tine.", ["I have a bad feeling about this. "] = "Am o presimțire proastă în legătură cu asta. ", ["These aren't the droids you're looking for."] = "Acestea nu sunt droizii pe care îi căutați.", ["A new hope!"] = "O nouă speranță!", [" The Force is strong with this one."] = " Forța este puternică în acesta.",
    ["Skin"] = "Skin", ["Classic"] = "Clasic", ["Star Wars"] = "Star Wars", ["Obi-Wan Kenobi (dedication)"] = "Obi-Wan Kenobi (dedicație)",
    ["The Force will be with you. Always."] = "Forța va fi cu tine. Mereu.", ["Dedicated to the master, Obi-Wan Kenobi. Hello there!"] = "Dedicat maestrului Obi-Wan Kenobi. Hello there!",
    ["Test login"] = "Testează utilizatorul și parola", ["Check for updates now"] = "Caută actualizare acum", ["Type user and password first."] = "Scrie mai întâi utilizatorul și parola.", ["Testing..."] = "Se testează...", ["Login OK. The user and password are valid."] = "Autentificare reușită. Utilizatorul și parola sunt valide.", ["Login failed: "] = "Autentificare eșuată: ", ["Could not check for updates: "] = "Nu s-a putut verifica actualizarea: ", ["You have the latest version: V"] = "Ai ultima versiune: V",
    ["Update now"] = "Actualizează acum", ["Update and restart VLC"] = "Actualizează și repornește VLC", ["Restarting VLC..."] = "Se repornește VLC...", ["Could not restart VLC. Close and reopen it."] = "VLC nu a putut fi repornit. Închide-l și deschide-l din nou.", ["Later"] = "Mai târziu", ["Installing..."] = "Se instalează...", ["Updated to V"] = "Actualizat la V",
    ["Close and reopen SubtitleHub."] = "Închide și redeschide SubtitleHub.", ["Update failed."] = "Actualizarea a eșuat.", ["A backup (.bak) is kept."] = "Se păstrează o copie de siguranță (.bak).",
    ["No video is playing."] = "Niciun videoclip nu rulează.", ["This is not a local file. Hash search is off."] = "Nu este un fișier local. Căutarea după hash nu este disponibilă.",
    ["This is not a local file."] = "Nu este un fișier local.", ["The site address must start with http:// or https:// and have no spaces."] = "Adresa site-ului trebuie să înceapă cu http:// sau https:// și să nu aibă spații.",
    ["No hash: "] = "Fără hash: ", [". Use Search by name."] = ". Folosește Caută după nume.", ["Searching by hash..."] = "Se caută după hash...", ["Searching by name..."] = "Se caută după nume...",
    ["Search failed: "] = "Căutarea a eșuat: ", [" result(s) by hash. Pick one and click Download."] = " rezultat(e) după hash. Alege unul și apasă Descarcă.",
    ["No result by hash. Searching by name..."] = "Niciun rezultat după hash. Se caută după nume...", ["Type a title first."] = "Scrie mai întâi un titlu.", ["No results."] = "Niciun rezultat.",
    [" result(s). Pick one and click Download."] = " rezultat(e). Alege unul și apasă Descarcă.", ["Pick a result in the list first."] = "Alege mai întâi un rezultat din listă.",
    ["Downloading..."] = "Se descarcă...", ["Download failed: "] = "Descărcarea a eșuat: ", ["Saved "] = "Salvat ", ["Loaded "] = "Încărcat ", ["Loaded: "] = "Încărcat: ",
    ["Opened SubtitleHub in your browser."] = "SubtitleHub a fost deschis în browser.", ["Opened the video folder."] = "Folderul videoclipului a fost deschis.", ["File not found: "] = "Fișier negăsit: ",
    ["No subtitle file found in: "] = "Nu s-a găsit niciun fișier de subtitrare în: ", [". Type the full path of the file in the box."] = ". Scrie calea completă a fișierului în casetă.",
    ["Login failed ("] = "Autentificarea a eșuat (", ["). Using anonymous access."] = "). Se folosește accesul anonim.", ["Settings saved."] = "Setări salvate.",
    ["English"] = "Engleză", ["Spanish"] = "Spaniolă", ["French"] = "Franceză", ["German"] = "Germană", ["Italian"] = "Italiană", ["Portuguese (PT)"] = "Portugheză (PT)", ["Portuguese (BR)"] = "Portugheză (BR)",
    ["Romanian"] = "Română", ["Russian"] = "Rusă", ["Dutch"] = "Olandeză", ["Polish"] = "Poloneză", ["Turkish"] = "Turcă", ["Arabic"] = "Arabă", ["Chinese (simplified)"] = "Chineză (simplificată)",
    ["Japanese"] = "Japoneză", ["Korean"] = "Coreeană", ["Swedish"] = "Suedeză", ["Greek"] = "Greacă", ["Hebrew"] = "Ebraică", ["Hungarian"] = "Maghiară", ["Czech"] = "Cehă", ["Ukrainian"] = "Ucraineană", ["Bulgarian"] = "Bulgară",
  },
}
SH.TR = TR

local ui_lang = "en"
local skin = "obiwan" -- "obiwan" (lines of Obi-Wan Kenobi), "starwars" (film lines) or "classic" (plain)

-- "es_ES.UTF-8" -> "es", "ro_RO" -> "ro", anything else -> "en".
function SH.ui_from_locale(getenv)
  local raw = (getenv("LC_ALL") or getenv("LC_MESSAGES") or getenv("LANG") or ""):lower()
  if raw:match("^es") then return "es" end
  if raw:match("^ro") then return "ro" end
  return "en"
end

-- Choose the interface language from the settings ("auto" follows the system).
function SH.set_ui(c)
  local u = c and c.ui or "auto"
  if u ~= "es" and u ~= "ro" and u ~= "en" then u = SH.ui_from_locale(os.getenv) end
  ui_lang = u
  skin = (c and c.skin == "classic" and "classic") or (c and c.skin == "starwars" and "starwars") or "obiwan"
  return u
end

-- Text in the interface language. Unknown text stays in English.
local function T(s)
  local t = TR[ui_lang]
  return (t and t[s]) or s
end
SH.T = T

-- Film lines of the skins. The Star Wars text is the key. The Obi-Wan skin says the same thing with lines of Obi-Wan
-- Kenobi. In the classic skin the lines are empty.
local OBI = {
  ["May the Force be with you."] = "The Force will be with you. Always.",
  ["A new hope!"] = "Hello there!",
  [" The Force is strong with this one."] = " The Force will be with you. Always.",
}
local function Q(s)
  if skin == "classic" then return "" end
  if skin == "obiwan" and OBI[s] then return T(OBI[s]) end
  return T(s)
end
local function QS(s)
  local q = Q(s)
  return q ~= "" and (" " .. q) or ""
end
SH.Q, SH.QS = Q, QS

-- VLC extension interface ------------------------------------------------------------------

local dlg, w, results, conf = nil, {}, {}, nil
local show_main

function descriptor()
  return {
    title = "SubtitleHub",
    version = VERSION,
    author = "SubtitleHub contributors",
    url = "https://github.com/obywans/subtitle-hub",
    shortdesc = "SubtitleHub",
    description = "Free and open. No sign-up, no ads. Search, download, load and translate subtitles from several free sources.",
    capabilities = {},
  }
end

local function status(msg) if w.status then w.status:set_text(msg) end if dlg and dlg.update then dlg:update() end end

local function current_video()
  local item = vlc.input and vlc.input.item and vlc.input.item()
  if not item then return nil, T("No video is playing.") end
  local path = SH.uri_to_path(item:uri())
  if not path then return { name = item:name() or "" }, T("This is not a local file. Hash search is off.") end
  return { path = path, name = select(2, SH.split_path(path)) }
end

local function api_key() return (conf and conf.apikey ~= "" and conf.apikey) or DEFAULT_KEY end

-- The drop-down value is the position in LANGS, or 0 for "none".
local function lang_code(widget, allow_none)
  local idx = tonumber((widget:get_value()))
  if not idx or idx == 0 then return allow_none and "" or SH.LANGS[1][1] end
  return SH.LANGS[idx][1]
end

local function fill_lang_dropdown(widget, current, allow_none)
  local first
  for i, l in ipairs(SH.LANGS) do if l[1] == current then first = i end end
  if first then widget:add_value(T(SH.LANGS[first][2]), first)
  elseif allow_none then widget:add_value(T("(none)"), 0) end
  if allow_none and first then widget:add_value(T("(none)"), 0) end
  for i, l in ipairs(SH.LANGS) do if i ~= first then widget:add_value(T(l[2]), i) end end
end

-- Preferred languages in order, without repeats.
function SH.pref_list(c)
  local out, seen = {}, {}
  for _, code in ipairs({ c.lang, c.lang2, c.lang3 }) do
    if code and code ~= "" and not seen[code] then seen[code] = true; out[#out + 1] = code end
  end
  return out
end

local function read_main()
  local c = {}
  for k, v in pairs(conf) do c[k] = v end
  c.site = DEFAULT_SITE
  c.to = w.to:get_text()
  c.lang = lang_code(w.lang, false)
  c.lang2 = lang_code(w.lang2, true)
  c.lang3 = lang_code(w.lang3, true)
  conf = c
  SH.save_conf(c)
  return c
end

local function show_results(list)
  results = list
  w.list:clear()
  for i, r in ipairs(list) do w.list:add_value(SH.result_label(r), i) end
end

local function ensure_login()
  if conf.username == "" or conf.password == "" or session.token then return end
  local ok, err = SH.login(conf.username, conf.password, api_key(), vlc.config.userdatadir() .. "/subtitle-hub-body.json")
  if not ok then status(T("Login failed (") .. tostring(err) .. T("). Using anonymous access.")) end
end

local function run_search(p, prefs)
  local list, notes = SH.search_all(p, { key = api_key(), prefs = prefs, sources = { opensubtitles = conf.source_os ~= "no", gestdown = conf.source_gd ~= "no", yts = conf.source_yts ~= "no", tsdb = conf.source_ts ~= "no" } })
  if #list == 0 and #notes > 0 then return nil, table.concat(notes, " ") end
  return list, notes
end

local function do_search(by_hash)
  local c = read_main()
  if not c then return end
  ensure_login()
  local v, why = current_video()
  local prefs = SH.pref_list(c)
  local langs = table.concat(prefs, ",")
  if by_hash then
    if not v or not v.path then status(why or T("This is not a local file.")); return end
    local h, size = SH.moviehash(v.path)
    if not h then status(T("No hash: ") .. tostring(size) .. T(". Use Search by name.")); return end
    status(T("Searching by hash..."))
    local list, err = run_search({ languages = langs, hash = h }, prefs)
    if not list then show_results({}); status(Q("I have a bad feeling about this. ") .. T("Search failed: ") .. tostring(err)); return end
    if #list > 0 then
      show_results(list)
      status(#list .. T(" result(s) by hash. Pick one and click Download."))
      return
    end
    status(T("No result by hash. Searching by name..."))
  end
  -- Name search. If the fields still hold the local guess, GuessIt refines title, season and episode.
  local title = SH.trim(w.title:get_text())
  local season, episode = tonumber(w.season:get_text()), tonumber(w.episode:get_text())
  if v and v.name and v.name ~= "" and (title == "" or (title == (SH.guess(v.name))) and not season and not episode) then
    local g = SH.guessit(v.name, api_key())
    if g then
      title, season, episode = g.title, g.season, g.episode
      w.title:set_text(title); w.season:set_text(season and tostring(season) or ""); w.episode:set_text(episode and tostring(episode) or "")
    end
  end
  if title == "" then status(T("Type a title first.")); return end
  status(T("Searching by name..."))
  local list, notes = run_search({ languages = langs, query = title, season = season, episode = episode }, prefs)
  if not list then show_results({}); status(Q("I have a bad feeling about this. ") .. T("Search failed: ") .. tostring(notes)); return end
  show_results(list)
  local extra = (type(notes) == "table" and #notes > 0) and (" " .. table.concat(notes, " ")) or ""
  status(#list == 0 and ((skin ~= "classic" and T("These aren't the droids you're looking for.") or T("No results.")) .. extra) or (#list .. T(" result(s). Pick one and click Download.") .. extra))
end

local function on_download()
  local v, why = current_video()
  if not v or not v.path then status(why or T("This is not a local file.")); return end
  local sel = w.list:get_selection()
  local idx
  for k in pairs(sel or {}) do idx = k end
  local r = idx and results[tonumber(idx)]
  if not r then status(T("Pick a result in the list first.")); return end
  ensure_login()
  local lang = tostring(r.lang):lower()
  local body = vlc.config.userdatadir() .. "/subtitle-hub-body.json"
  local cache = vlc.config.userdatadir() .. "/subtitle-hub-cache/" .. select(2, SH.split_path(SH.target_name(v.path, lang, function() return false end, conf.langext ~= "no")))
  local save_next = conf.behavior ~= "load_only"
  local target = save_next and SH.target_name(v.path, lang, SH.file_exists, conf.langext ~= "no") or cache
  status(T("Downloading..."))
  local msg, err = SH.download(r, target, api_key(), body)
  if not msg and save_next then
    -- The video folder may be read-only. Try the VLC user folder.
    msg, err = SH.download(r, cache, api_key(), body)
    if msg then target = cache end
  end
  if not msg then status(Q("I have a bad feeling about this. ") .. T("Download failed: ") .. tostring(err)); return end
  if conf.removetags == "yes" then SH.clean_tags(target) end
  local name = select(2, SH.split_path(target))
  if conf.behavior == "save_only" then status(T("Saved ") .. name .. ". " .. msg .. QS("May the Force be with you.")); return end
  vlc.input.add_subtitle(target, true)
  status(T("Loaded ") .. name .. ". " .. msg .. QS("May the Force be with you."))
end

local function on_open_web()
  local c = read_main()
  if not c then return end
  local v, why = current_video()
  if not v then status(why); return end
  local hash, size
  if v.path then local h, s = SH.moviehash(v.path); if h then hash, size = h, s end end
  -- The subtitle file next to the video (if VLC lets us read the folder), so the web page can find it by itself.
  local sub
  if v.path and vlc.net and vlc.net.opendir then
    local okd, names = pcall(vlc.net.opendir, (SH.split_path(v.path)))
    if okd and type(names) == "table" then sub = SH.pick_sub(names, SH.strip_ext(v.name), c.to) end
  end
  local url = SH.build_url(c.site, { name = v.name, hash = hash, size = size, lang = c.lang, to = c.to, dir = v.path and SH.parent_name(v.path) or "", sub = sub })
  os.execute(SH.open_command(url, SH.os_name()))
  status(T("Opened SubtitleHub in your browser."))
end

local function on_folder()
  local v, why = current_video()
  if not v or not v.path then status(why or T("This is not a local file.")); return end
  os.execute(SH.folder_command(v.path, SH.os_name()))
  status(T("Opened the video folder."))
end

local function on_load()
  if not read_main() then return end
  local typed = SH.clean_path(w.path:get_text())
  if typed ~= "" and SH.is_subtitle_path(typed) then
    if not SH.file_exists(typed) then status(T("File not found: ") .. typed); return end
    vlc.input.add_subtitle(typed, true)
    status(T("Loaded: ") .. select(2, SH.split_path(typed)) .. QS("May the Force be with you."))
    return
  end
  local v, why = current_video()
  if not v or not v.path then status(why or T("This is not a local file.")); return end
  local langs = {}
  for _, l in ipairs(SH.split_langs(conf.to)) do langs[#langs + 1] = l end
  for _, l in ipairs(SH.pref_list(conf)) do langs[#langs + 1] = l end
  local dirs
  if typed ~= "" then dirs = { typed }
  else
    dirs = { (SH.split_path(v.path)) }
    local dl = SH.downloads_dir(SH.os_name(), os.getenv)
    if dl then dirs[#dirs + 1] = dl end
  end
  local found = SH.find_subtitle(v.path, langs, SH.file_exists, dirs)
  if not found then status(T("No subtitle file found in: ") .. table.concat(dirs, " ; ") .. T(". Type the full path of the file in the box.")); return end
  vlc.input.add_subtitle(found, true)
  status(T("Loaded: ") .. found .. QS("May the Force be with you."))
end

-- Settings window ---------------------------------------------------------------------------------

local BEHAVIORS = { { "save_load", "Save and load" }, { "load_only", "Load only" }, { "save_only", "Save only" } }
local YESNO = { { "yes", "Yes" }, { "no", "No" } }
local SKIN_CHOICES = { { "obiwan", "Obi-Wan Kenobi (dedication)" }, { "starwars", "Star Wars" }, { "classic", "Classic" } }
local UI_CHOICES = { { "auto", "Auto" }, { "en", "English" }, { "es", "Español" }, { "ro", "Română" } }

local function fill_choice(widget, choices, current)
  local first
  for i, ch in ipairs(choices) do if ch[1] == current then first = i end end
  first = first or 1
  widget:add_value(T(choices[first][2]), first)
  for i, ch in ipairs(choices) do if i ~= first then widget:add_value(T(ch[2]), i) end end
end

local show_update

local function show_config()
  if dlg then dlg:delete() end
  w = {}
  dlg = vlc.dialog(T("SubtitleHub - Settings"))
  dlg:add_label(T("API key (optional)"), 1, 1, 1, 1)
  w.apikey = dlg:add_text_input(conf.apikey, 2, 1, 2, 1)
  dlg:add_label(T("OpenSubtitles.com user"), 1, 2, 1, 1)
  w.username = dlg:add_text_input(conf.username, 2, 2, 2, 1)
  dlg:add_label(T("Password"), 1, 3, 1, 1)
  w.password = dlg:add_text_input(conf.password, 2, 3, 2, 1)
  dlg:add_label(T("Download"), 1, 4, 1, 1)
  w.behavior = dlg:add_dropdown(2, 4, 2, 1)
  fill_choice(w.behavior, BEHAVIORS, conf.behavior)
  dlg:add_label(T("Language code in file name"), 1, 5, 1, 1)
  w.langext = dlg:add_dropdown(2, 5, 2, 1)
  fill_choice(w.langext, YESNO, conf.langext)
  dlg:add_label(T("Remove tags (italics...)"), 1, 6, 1, 1)
  w.removetags = dlg:add_dropdown(2, 6, 2, 1)
  fill_choice(w.removetags, { { "no", "No" }, { "yes", "Yes" } }, conf.removetags)
  dlg:add_label(T("Source: OpenSubtitles.com"), 1, 7, 1, 1)
  w.source_os = dlg:add_dropdown(2, 7, 2, 1)
  fill_choice(w.source_os, YESNO, conf.source_os)
  dlg:add_label(T("Source: Gestdown (TV, no account)"), 1, 8, 1, 1)
  w.source_gd = dlg:add_dropdown(2, 8, 2, 1)
  fill_choice(w.source_gd, YESNO, conf.source_gd)
  dlg:add_label(T("Source: YTS-Subs (movies, no account)"), 1, 9, 1, 1)
  w.source_yts = dlg:add_dropdown(2, 9, 2, 1)
  fill_choice(w.source_yts, YESNO, conf.source_yts)
  dlg:add_label(T("Source: The Subtitle DB (movies, TV, no account)"), 1, 10, 1, 1)
  w.source_ts = dlg:add_dropdown(2, 10, 2, 1)
  fill_choice(w.source_ts, YESNO, conf.source_ts)
  dlg:add_label(T("Interface language"), 1, 12, 1, 1)
  w.ui = dlg:add_dropdown(2, 12, 2, 1)
  fill_choice(w.ui, UI_CHOICES, conf.ui)
  dlg:add_label(T("Skin"), 1, 13, 1, 1)
  w.skin = dlg:add_dropdown(2, 13, 2, 1)
  fill_choice(w.skin, SKIN_CHOICES, conf.skin)
  dlg:add_label(T("Check for updates at start"), 1, 11, 1, 1)
  w.autoupdate = dlg:add_dropdown(2, 11, 2, 1)
  fill_choice(w.autoupdate, YESNO, conf.autoupdate)
  w.msg = dlg:add_label("", 1, 16, 3, 1)
  local function msg(t) w.msg:set_text(t); if dlg.update then dlg:update() end end
  dlg:add_button(T("Test login"), function()
    local user, pass = SH.trim(w.username:get_text()), w.password:get_text()
    if user == "" or pass == "" then msg(T("Type user and password first.")); return end
    local key = SH.trim(w.apikey:get_text())
    if key == "" then key = DEFAULT_KEY end
    msg(T("Testing..."))
    local ok, err = SH.login(user, pass, key, vlc.config.userdatadir() .. "/subtitle-hub-body.json")
    msg(ok and T("Login OK. The user and password are valid.") or (T("Login failed: ") .. tostring(err)))
  end, 1, 14, 1, 1)
  dlg:add_button(T("Check for updates now"), function()
    msg(T("Testing..."))
    local info, err = SH.check_update()
    if info then show_update(info); return end
    msg(err and (T("Could not check for updates: ") .. tostring(err)) or (T("You have the latest version: V") .. VERSION))
  end, 2, 14, 2, 1)
  dlg:add_button(T("Save"), function()
    local c = {}
    for k, v in pairs(conf) do c[k] = v end
    c.apikey = SH.trim(w.apikey:get_text())
    c.username = SH.trim(w.username:get_text())
    c.password = w.password:get_text()
    c.behavior = BEHAVIORS[tonumber((w.behavior:get_value())) or 1][1]
    c.langext = YESNO[tonumber((w.langext:get_value())) or 1][1]
    c.removetags = ({ "no", "yes" })[tonumber((w.removetags:get_value())) or 1]
    c.source_os = YESNO[tonumber((w.source_os:get_value())) or 1][1]
    c.source_gd = YESNO[tonumber((w.source_gd:get_value())) or 1][1]
    c.source_yts = YESNO[tonumber((w.source_yts:get_value())) or 1][1]
    c.source_ts = YESNO[tonumber((w.source_ts:get_value())) or 1][1]
    c.autoupdate = YESNO[tonumber((w.autoupdate:get_value())) or 1][1]
    c.ui = UI_CHOICES[tonumber((w.ui:get_value())) or 1][1]
    c.skin = SKIN_CHOICES[tonumber((w.skin:get_value())) or 1][1]
    SH.set_ui(c)
    conf = c
    session.token = nil
    session.base = API
    SH.save_conf(c)
    show_main(T("Settings saved.") .. QS("May the Force be with you."))
  end, 2, 15, 1, 1)
  dlg:add_button(T("Back"), function() show_main() end, 3, 15, 1, 1)
  dlg:add_label(T("Login is optional (more quota). SubtitleHub V") .. VERSION, 1, 17, 3, 1)
end

-- Main window ---------------------------------------------------------------------------------

function show_main(message)
  if dlg then dlg:delete() end
  w = {}
  dlg = vlc.dialog("SubtitleHub")
  local v = current_video()
  local title, season, episode = "", nil, nil
  if v and v.name and v.name ~= "" then title, season, episode = SH.guess(v.name) end

  -- Four columns: label, field, label, field. Buttons span two columns so their text fits.
  dlg:add_label(T("Language"), 1, 1, 1, 1)
  w.lang = dlg:add_dropdown(2, 1, 1, 1)
  fill_lang_dropdown(w.lang, conf.lang, false)
  dlg:add_label(T("Lang 2"), 3, 1, 1, 1)
  w.lang2 = dlg:add_dropdown(4, 1, 1, 1)
  fill_lang_dropdown(w.lang2, conf.lang2, true)
  dlg:add_label(T("Lang 3"), 1, 2, 1, 1)
  w.lang3 = dlg:add_dropdown(2, 2, 1, 1)
  fill_lang_dropdown(w.lang3, conf.lang3, true)
  dlg:add_label(T("Title"), 1, 3, 1, 1)
  w.title = dlg:add_text_input(title or "", 2, 3, 3, 1)
  dlg:add_label(T("Season"), 1, 4, 1, 1)
  w.season = dlg:add_text_input(season and tostring(season) or "", 2, 4, 1, 1)
  dlg:add_label(T("Episode"), 3, 4, 1, 1)
  w.episode = dlg:add_text_input(episode and tostring(episode) or "", 4, 4, 1, 1)

  dlg:add_button(T("Search by hash"), function() do_search(true) end, 1, 5, 2, 1)
  dlg:add_button(T("Search by name"), function() do_search(false) end, 3, 5, 2, 1)
  dlg:add_button(T("Download selected"), on_download, 1, 6, 4, 1)
  w.list = dlg:add_list(1, 7, 4, 1)
  dlg:add_label(T("OS OpenSubtitles  GD Gestdown  YT YTS-Subs  TS Subtitle DB  * hash  T trusted"), 1, 8, 4, 1)

  dlg:add_label(T("Subtitle file or folder"), 1, 9, 1, 1)
  w.path = dlg:add_text_input("", 2, 9, 3, 1)
  dlg:add_button(T("Load subtitle"), on_load, 1, 10, 2, 1)
  dlg:add_button(T("Open video folder"), on_folder, 3, 10, 2, 1)
  dlg:add_button(T("Translate in SubtitleHub"), on_open_web, 1, 11, 2, 1)
  dlg:add_button(T("Settings"), show_config, 3, 11, 2, 1)
  dlg:add_label(T("Translate to"), 1, 12, 1, 1)
  w.to = dlg:add_text_input(conf.to, 2, 12, 1, 1)
  w.status = dlg:add_label("", 1, 13, 4, 1)
  local title_line = "SubtitleHub V" .. VERSION .. T(" - free and open, no sign-up, no ads")
  if skin ~= "classic" then title_line = '<b style="color:#c9a227">' .. title_line .. "</b>" end
  dlg:add_label(title_line, 1, 14, 4, 1)
  local ded = skin == "obiwan" and T("Dedicated to the master, Obi-Wan Kenobi. Hello there!") or T("obywans — in honour of the master, Obi-Wan Kenobi. Hello there!")
  if skin ~= "classic" then ded = '<i style="color:#4a90d9">' .. ded .. "</i>" end
  dlg:add_label(ded, 1, 15, 4, 1)
  status(message or (v and (select(2, SH.split_path(v.path or v.name or "")) or "") or T("No video is playing.")))
end

function show_update(info)
  if dlg then dlg:delete() end
  w = {}
  dlg = vlc.dialog(T("SubtitleHub update"))
  dlg:add_label(Q("A new hope!"), 1, 1, 2, 1)
  dlg:add_label(T("New version: SubtitleHub V") .. info.version, 1, 2, 2, 1)
  dlg:add_label(T("You have: V") .. VERSION, 1, 3, 2, 1)
  local function install(restart)
    w.status:set_text(T("Installing..."))
    w.hint:set_text("")
    if dlg.update then dlg:update() end
    local ok, err = SH.install_update(info, SH.self_path(), vlc.config.userdatadir() .. "/subtitle-hub-update.lua")
    if not ok then
      w.status:set_text(Q("I have a bad feeling about this. ") .. T("Update failed."))
      w.hint:set_text(tostring(err):sub(1, 90))
      return
    end
    w.status:set_text(T("Updated to V") .. info.version .. "." .. QS(" The Force is strong with this one."))
    if not restart then w.hint:set_text(T("Close and reopen SubtitleHub.")); return end
    w.hint:set_text(T("Restarting VLC..."))
    if dlg.update then dlg:update() end
    local started, why = SH.restart_vlc(nil, vlc.config.datadir(), vlc.config.userdatadir())
    if not started then w.hint:set_text(T("Could not restart VLC. Close and reopen it.") .. " (" .. tostring(why) .. ")") end
  end
  dlg:add_button(T("Update and restart VLC"), function() install(true) end, 1, 4, 2, 1)
  dlg:add_button(T("Update now"), function() install(false) end, 1, 5, 1, 1)
  dlg:add_button(T("Later"), function() show_main() end, 2, 5, 1, 1)
  w.status = dlg:add_label("", 1, 6, 2, 1)
  w.hint = dlg:add_label("", 1, 7, 2, 1)
  dlg:add_label(T("A backup (.bak) is kept."), 1, 8, 2, 1)
end

function activate()
  conf = SH.load_conf()
  SH.set_ui(conf)
  -- The check uses VLC's own network call, which has no timeout. After a failed check (offline), wait one hour.
  if conf.autoupdate ~= "no" and (os.time() - (tonumber(conf.updfail) or 0)) >= 3600 then
    local info, err = SH.check_update()
    if info then show_update(info); return end
    local failed = (err == "no answer")
    if failed or conf.updfail ~= "0" then
      conf.updfail = failed and tostring(os.time()) or "0"
      SH.save_conf(conf)
    end
  end
  show_main()
end

function close() vlc.deactivate() end
function deactivate() end
