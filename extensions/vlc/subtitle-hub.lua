--[[
Subtitle Hub for VLC 3.x
Finds the playing video, computes its OpenSubtitles hash, opens Subtitle Hub in your
browser, and loads the subtitle file that the web app saved next to the video.

The extension does not search, download or translate. The web app does that on your device.
License: MPL-2.0. Written for Lua 5.1 (VLC 3). VLC 4 is not tested.
Install: copy this file to the VLC "lua/extensions" folder (see docs/vlc.md).
--]]

local VERSION = "0.1.2"
local DEFAULT_SITE = "https://obywans.github.io/subtitle-hub/"
local CHUNK = 65536
local TWO32 = 4294967296

-- Pure helpers. Exposed as the global SH so test.lua can call them.
SH = {}

function SH.decode_uri(s)
  return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

function SH.url_encode(s)
  return (s:gsub("[^%w%-_%.~]", function(c) return string.format("%%%02X", c:byte()) end))
end

-- file:///home/a%20b/c.mkv -> /home/a b/c.mkv ; file:///C:/x/y.mkv -> C:/x/y.mkv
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

-- OpenSubtitles hash: file size + 64-bit little-endian words of the first and last 64 KiB.
-- Lua 5.1 numbers are doubles, so the 64-bit sum is kept as two 32-bit halves.
-- Returns hash, size  or  nil, reason.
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

-- Only http(s) sites without spaces or quotes. The URL goes to a shell command.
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
  if os_name == "windows" then
    return 'start "" "' .. url .. '"'
  end
  local q = "'" .. (url:gsub("'", "'\\''")) .. "'"
  if os_name == "darwin" then return "open " .. q end
  return "xdg-open " .. q .. " >/dev/null 2>&1 &"
end

-- Command that shows the video in the file manager.
function SH.folder_command(path, os_name)
  if os_name == "windows" then
    return 'explorer /select,"' .. path:gsub("/", "\\") .. '"'
  end
  local function q(s) return "'" .. (s:gsub("'", "'\\''")) .. "'" end
  if os_name == "darwin" then return "open -R " .. q(path) end
  local dir = SH.split_path(path)
  return "xdg-open " .. q(dir ~= "" and dir or ".") .. " >/dev/null 2>&1 &"
end

function SH.os_name()
  if package.config:sub(1, 1) == "\\" then return "windows" end
  local p = io.popen("uname -s 2>/dev/null")
  local s = p and p:read("*l") or ""
  if p then p:close() end
  return s:lower():find("darwin") and "darwin" or "linux"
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

-- Remove spaces and quotes (Windows Explorer "Copy as path" adds quotes).
function SH.clean_path(p)
  p = (p or ""):gsub("^%s+", ""):gsub("%s+$", "")
  return (p:gsub('^"(.*)"$', "%1"))
end

function SH.join(dir, name)
  if dir:match("[/\\]$") then return dir .. name end
  return dir .. "/" .. name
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
-- Order: for each folder, for each language in the list.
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

-- Name of the folder that holds the video ("/a/b/c.mkv" gives "b"). The web app compares it with the folder you pick.
function SH.parent_name(path)
  local dir = SH.split_path(path)
  return dir:match("([^/\\]+)[/\\]$") or ""
end

local function file_exists(p)
  local f = io.open(p, "rb")
  if f then f:close() return true end
  return false
end

-- Settings in the VLC user data folder: key=value lines.
local function conf_path() return vlc.config.userdatadir() .. "/subtitle-hub.conf" end

function SH.load_conf()
  local c = { site = DEFAULT_SITE, langs = "es,en", to = "" }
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
  f:write("site=" .. c.site .. "\nlangs=" .. c.langs .. "\nto=" .. c.to .. "\n")
  f:close()
  return true
end

-- VLC extension interface ------------------------------------------------------------------

local dlg, w = nil, {}

function descriptor()
  return {
    title = "Subtitle Hub",
    version = VERSION,
    author = "Subtitle Hub contributors",
    url = "https://github.com/obywans/subtitle-hub",
    shortdesc = "Subtitle Hub",
    description = "Find, translate and load subtitles with Subtitle Hub (runs in your browser).",
    capabilities = {},
  }
end

local function status(msg) if w.status then w.status:set_text(msg) end end

local function current_video()
  local item = vlc.input and vlc.input.item and vlc.input.item()
  if not item then return nil, "No video is playing." end
  local path = SH.uri_to_path(item:uri())
  if not path then return { name = item:name() or "" }, "This is not a local file. Hash search is off." end
  return { path = path, name = select(2, SH.split_path(path)) }
end

local function save_from_ui()
  local c = { site = w.site:get_text(), langs = w.langs:get_text(), to = w.to:get_text() }
  if c.site == "" then c.site = DEFAULT_SITE end
  if not SH.valid_site(c.site) then status("The site address must start with http:// or https:// and have no spaces."); return nil end
  SH.save_conf(c)
  return c
end

local function on_open()
  local c = save_from_ui()
  if not c then return end
  local v, why = current_video()
  if not v then status(why); return end
  local hash, size
  if v.path then
    local h, s = SH.moviehash(v.path)
    if h then hash, size = h, s else why = "No hash: " .. tostring(s) end
  end
  local url = SH.build_url(c.site, { name = v.name, hash = hash, size = size, lang = table.concat(SH.split_langs(c.langs), ","), to = c.to, dir = v.path and SH.parent_name(v.path) or "" })
  os.execute(SH.open_command(url, SH.os_name()))
  status("Opened Subtitle Hub in your browser." .. (why and (" " .. why) or ""))
end

local function on_folder()
  local v, why = current_video()
  if not v or not v.path then status(why or "This is not a local file."); return end
  os.execute(SH.folder_command(v.path, SH.os_name()))
  status("Opened the video folder.")
end

local function on_load()
  local c = save_from_ui()
  if not c then return end
  local v, why = current_video()
  if not v or not v.path then status(why or "This is not a local file."); return end
  local langs = {}
  for _, l in ipairs(SH.split_langs(c.to)) do langs[#langs + 1] = l end
  for _, l in ipairs(SH.split_langs(c.langs)) do langs[#langs + 1] = l end
  local found = SH.find_subtitle(v.path, langs, file_exists)
  if not found then status("No subtitle file found next to the video. Save one from Subtitle Hub first."); return end
  vlc.input.add_subtitle(found, true)
  status("Loaded: " .. select(2, SH.split_path(found)))
end

function activate()
  local c = SH.load_conf()
  dlg = vlc.dialog("Subtitle Hub")
  dlg:add_label("Site", 1, 1, 1, 1)
  w.site = dlg:add_text_input(c.site, 2, 1, 3, 1)
  dlg:add_label("Languages (comma)", 1, 2, 1, 1)
  w.langs = dlg:add_text_input(c.langs, 2, 2, 3, 1)
  dlg:add_label("Translate to", 1, 3, 1, 1)
  w.to = dlg:add_text_input(c.to, 2, 3, 3, 1)
  dlg:add_button("Open in Subtitle Hub", on_open, 1, 4, 2, 1)
  dlg:add_button("Load subtitle from video folder", on_load, 3, 4, 2, 1)
  w.status = dlg:add_label("", 1, 5, 4, 1)
  local v, why = current_video()
  status(v and (why or v.name) or why)
end

function close() vlc.deactivate() end
function deactivate() end
