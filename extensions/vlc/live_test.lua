-- Manual test against the real services (uses curl; one download from each source).
-- Run: lua extensions/vlc/live_test.lua
local TMP = os.getenv("TMPDIR") or "/tmp"
vlc = { config = { userdatadir = function() return TMP end } }
dofile("extensions/vlc/subtitle-hub.lua")

local function check(name, r, target, body)
  local msg, err = SH.download(r, target, nil, body)
  assert(msg, name .. " download failed: " .. tostring(err))
  local f = assert(io.open(target, "rb"))
  local head = f:read(200)
  f:close()
  print(name, msg)
  print("  first bytes:", (head:gsub("\r?\n", " | ")))
  assert(head:find("-->", 1, true), name .. ": file is not an SRT")
  os.remove(target)
end

-- OpenSubtitles.com (movie, by name)
local list, err = SH.search({ query = "the matrix", languages = "es" }, nil)
assert(list, "OpenSubtitles search failed: " .. tostring(err))
print("OpenSubtitles results:", #list, SH.result_label(list[1]))
check("OpenSubtitles", list[1], TMP .. "/sh-live-os.srt", TMP .. "/sh-live-body.json")

-- Gestdown (TV series, no account)
local all, notes = SH.search_all({ query = "The Office (US)", season = 1, episode = 1, languages = "es,en" },
  { prefs = { "es", "en" }, sources = { opensubtitles = false, gestdown = true } })
print("Gestdown results:", #all, #notes > 0 and notes[1] or "")
assert(#all > 0, "Gestdown returned no results")
print(SH.result_label(all[1]))
check("Gestdown", all[1], TMP .. "/sh-live-gd.srt", TMP .. "/sh-live-body.json")
-- The Subtitle DB (movies and series, no account)
local tall, tnotes = SH.search_all({ query = "The Matrix", languages = "ro,en" },
  { prefs = { "ro", "en" }, sources = { opensubtitles = false, gestdown = false, yts = false, tsdb = true } })
print("The Subtitle DB results:", #tall, #tnotes > 0 and tnotes[1] or "")
assert(#tall > 0, "The Subtitle DB returned no results")
check("The Subtitle DB", tall[1], TMP .. "/sh-live-ts.srt", TMP .. "/sh-live-body.json")

-- YTS-Subs (movies, no account; needs unzip on macOS and Linux, tar on Windows)
local yall, ynotes = SH.search_all({ query = "The Matrix", languages = "es,en" },
  { prefs = { "es", "en" }, sources = { opensubtitles = false, gestdown = false, yts = true } })
print("YTS-Subs results:", #yall, #ynotes > 0 and ynotes[1] or "")
assert(#yall > 0, "YTS-Subs returned no results")
print(SH.result_label(yall[1]))
check("YTS-Subs", yall[1], TMP .. "/sh-live-yts.srt", TMP .. "/sh-live-body.json")
-- Self update against the real GitHub release (as if this copy were V0.0.1)
local info, uerr = SH.check_update(nil, "0.0.1")
assert(info, "update check failed: " .. tostring(uerr))
print("Latest release:", info.version, info.url)
local upath = TMP .. "/sh-live-update.lua"
os.remove(upath)
local ok, ierr = SH.install_update(info, upath, TMP .. "/sh-live-update-dl.lua")
assert(ok, "install failed: " .. tostring(ierr))
local uf = assert(io.open(upath, "rb")); local utext = uf:read("*a"); uf:close()
assert(utext:match('local VERSION = "([%d%.]+)"') == info.version, "installed file has another version")
print("Installed file:", #utext, "bytes, version", info.version)
os.remove(upath)
print("live test passed")
