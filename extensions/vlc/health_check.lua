-- Weekly health check: one search to each source. No download (no quota used).
-- Run: lua extensions/vlc/health_check.lua   Exit code 1 if a source fails.
local TMP = os.getenv("TMPDIR") or "/tmp"
vlc = { config = { userdatadir = function() return TMP end } }
dofile("extensions/vlc/subtitle-hub.lua")

local failed = {}
local function check(name, ok, detail)
  print((ok and "OK    " or "FAIL  ") .. name .. (detail and ("  " .. detail) or ""))
  if not ok then failed[#failed + 1] = name .. ": " .. tostring(detail) end
end

local list, err = SH.search({ query = "the matrix", languages = "en" }, nil)
check("OpenSubtitles.com search", list and #list > 0, list and (#list .. " results") or tostring(err))

local all, notes = SH.search_all({ query = "The Office (US)", season = 1, episode = 1, languages = "en" },
  { prefs = { "en" }, sources = { opensubtitles = false, gestdown = true } })
check("Gestdown search", all and #all > 0, all and (#all .. " results") or table.concat(notes or {}, " "))

local yts, ynotes = SH.search_all({ query = "The Matrix", languages = "en" },
  { prefs = { "en" }, sources = { opensubtitles = false, gestdown = false, yts = true } })
check("YTS-Subs search", yts and #yts > 0, yts and (#yts .. " results") or table.concat(ynotes or {}, " "))

local tsr, tsnotes = SH.search_all({ query = "The Matrix", languages = "en" },
  { prefs = { "en" }, sources = { opensubtitles = false, gestdown = false, yts = false, tsdb = true } })
check("The Subtitle DB search", tsr and #tsr > 0, tsr and (#tsr .. " results") or table.concat(tsnotes or {}, " "))

if #failed > 0 then
  local f = io.open(os.getenv("HEALTH_REPORT") or (TMP .. "/health-report.txt"), "w")
  if f then f:write(table.concat(failed, "\n") .. "\n"); f:close() end
  os.exit(1)
end
print("all sources answer")
