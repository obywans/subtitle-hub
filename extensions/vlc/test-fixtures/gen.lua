-- Deterministic subtitle text for the ZIP tests (same output on every run).
local M = {}
function M.srt(lines)
  local seed = 12345
  local function rnd(n) seed = (seed * 1103515245 + 12345) % 2147483648; return seed % n + 1 end
  local words = { "hello", "world", "subtitle", "movie", "night", "street", "ñandú", "¿qué?", "señor", "dream", "river", "light", "time", "again", "never", "home" }
  local t = {}
  for i = 1, lines do
    local s = i * 3
    t[#t + 1] = string.format("%d\n00:%02d:%02d,000 --> 00:%02d:%02d,500\n%s %s %s\n", i, math.floor(s / 60) % 60, s % 60, math.floor(s / 60) % 60, (s + 2) % 60, words[rnd(#words)], words[rnd(#words)], words[rnd(#words)])
  end
  return table.concat(t, "\n")
end
return M
