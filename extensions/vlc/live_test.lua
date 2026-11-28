-- Manual test against the real OpenSubtitles.com API (uses curl and one download from the daily quota).
-- Run: lua extensions/vlc/live_test.lua
local TMP = os.getenv("TMPDIR") or "/tmp"
vlc = { config = { userdatadir = function() return TMP end } }
dofile("extensions/vlc/subtitle-hub.lua")

local list, err = SH.search({ query = "the matrix", languages = "es", year = nil }, nil)
assert(list, "search failed: " .. tostring(err))
print("results:", #list, SH.result_label(list[1]))
local target = TMP .. "/sh-live-test.es.srt"
os.remove(target)
local msg, derr = SH.download(list[1], target, nil, TMP .. "/sh-live-body.json")
assert(msg, "download failed: " .. tostring(derr))
local f = assert(io.open(target, "rb"))
local head = f:read(120)
f:close()
print(msg)
print("first bytes:", (head:gsub("\r?\n", " | ")))
assert(head:find("-->", 1, true), "file is not an SRT")
os.remove(target)
print("live test passed")
