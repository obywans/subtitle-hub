-- Run: lua extensions/vlc/test.lua   (from the repository root)
-- Tests the helpers and the dialog logic with a fake "vlc" table and a fake network runner.
-- The real API call is in extensions/vlc/live_test.lua (manual).
local TMP = os.getenv("TMPDIR") or "/tmp"
vlc = { config = { userdatadir = function() return TMP end }, input = {}, dialog = function() end }
dofile("extensions/vlc/subtitle-hub.lua")

local fails = 0
local function eq(a, b, name)
  if a ~= b then fails = fails + 1; print("FAIL " .. name .. ": got [" .. tostring(a) .. "] expected [" .. tostring(b) .. "]") end
end

-- paths and text
eq(SH.uri_to_path("file:///home/a%20b/c%C3%A9.mkv"), "/home/a b/c\195\169.mkv", "uri unix")
eq(SH.uri_to_path("file:///C:/Users/x/v.mkv"), "C:/Users/x/v.mkv", "uri windows")
eq(SH.uri_to_path("http://x/y"), nil, "uri http")
eq(SH.url_encode("The Show S01E02.mkv"), "The%20Show%20S01E02.mkv", "encode")
eq(SH.query_encode("the show"), "the+show", "query encode")
eq(SH.url_encode("a&b=c#d"), "a%26b%3Dc%23d", "encode reserved")
local d, f = SH.split_path("/a/b/c.mkv"); eq(d, "/a/b/", "dir"); eq(f, "c.mkv", "file")
d, f = SH.split_path("C:\\v\\c.mkv"); eq(d, "C:\\v\\", "dir win"); eq(f, "c.mkv", "file win")
eq(SH.strip_ext("Movie.2020.mkv"), "Movie.2020", "strip")
eq(SH.parent_name("/Users/a/Movies/The Show/ep1.mkv"), "The Show", "parent")
eq(SH.parent_name("C:\\v\\Films\\a.mkv"), "Films", "parent win")
eq(SH.parent_name("a.mkv"), "", "parent none")
eq(SH.clean_path('  "C:\\a b\\x.srt" '), "C:\\a b\\x.srt", "clean quotes")
eq(SH.is_subtitle_path("C:\\a\\x.SRT"), true, "ext srt")
eq(SH.is_subtitle_path("C:\\a\\Downloads"), false, "folder")
eq(SH.join("C:\\d\\", "a.srt"), "C:\\d\\a.srt", "join slash")
eq(SH.join("/d", "a.srt"), "/d/a.srt", "join none")
eq(SH.downloads_dir("windows", function(k) return k == "USERPROFILE" and "C:\\Users\\x" or nil end), "C:\\Users\\x\\Downloads", "dl win")
eq(SH.downloads_dir("darwin", function(k) return k == "HOME" and "/Users/x" or nil end), "/Users/x/Downloads", "dl mac")
local l = SH.split_langs("es, EN;pt-br"); eq(#l, 3, "langs n"); eq(l[1], "es", "l1"); eq(l[3], "pt-br", "l3")

-- guess title, season, episode
local t, s, e = SH.guess("The.Show.S02E05.1080p.mkv"); eq(t, "The Show", "guess title"); eq(s, 2, "guess s"); eq(e, 5, "guess e")
t, s, e = SH.guess("Series 3x07.avi"); eq(t, "Series", "guess title 2"); eq(s, 3, "guess s2"); eq(e, 7, "guess e2")
t, s, e = SH.guess("Some_Movie_(2019)_BluRay.mp4"); eq(t, "Some Movie", "guess movie"); eq(s, nil, "guess no season")

-- sites and commands
eq(SH.valid_site("https://user.github.io/subtitle-hub/"), true, "site ok")
eq(SH.valid_site("https://x.io/a b"), false, "site space")
eq(SH.valid_site("https://x.io/'; rm -rf ~"), false, "site quote")
eq(SH.valid_site("javascript:alert(1)"), false, "site scheme")
eq(SH.build_url("https://u.github.io/hub", { name = "A B.mkv", hash = "00ff", size = 12, lang = "es", to = "" }), "https://u.github.io/hub/#/vlc?name=A%20B.mkv&hash=00ff&size=12&lang=es", "build_url")
eq(SH.open_command("https://x/#/a?b=c&d=e", "darwin"), "open 'https://x/#/a?b=c&d=e'", "open mac")
eq(SH.open_command("https://x/", "windows"), 'start "" "https://x/"', "open win")
eq(SH.folder_command("C:/v/a b/x.mkv", "windows"), 'explorer /select,"C:\\v\\a b\\x.mkv"', "folder win")
eq(SH.folder_command("/v/it's/x.mkv", "darwin"), "open -R '/v/it'\\''s/x.mkv'", "folder mac")
eq(SH.find_subtitle("/v/Movie.mkv", { "es", "en" }, function(p) return p == "/v/Movie.en.srt" or p == "/v/Movie.es.vtt" end), "/v/Movie.es.vtt", "find prefers first lang")
eq(SH.find_subtitle("/v/Movie.mkv", { "es" }, function(p) return p == "/dl/Movie.es.srt" end, { "/v/", "/dl" }), "/dl/Movie.es.srt", "find in downloads")
eq(SH.find_subtitle("/v/Movie.mkv", { "fr" }, function() return false end), nil, "find none")

-- JSON (the unicode escapes are built by concatenation)
local js = '{"a":[1,2.5,-3e2,true,false,null],"s":"x\\n\\' .. 'u00e9\\' .. 'ud83d\\' .. 'ude00\\"q","o":{"k":"v"},"e":[],"n":null}'
local j = SH.json_decode(js)
eq(j.a[2], 2.5, "json float"); eq(j.a[3], -300, "json exp"); eq(j.a[4], true, "json true"); eq(j.a[5], false, "json false")
eq(j.s, 'x\n\195\169\240\159\152\128"q', "json string escapes")
eq(j.o.k, "v", "json nested"); eq(#j.e, 0, "json empty array"); eq(j.n, nil, "json null")
eq(pcall(SH.json_decode, "<html>"), false, "json bad input")
eq(pcall(SH.json_decode, '{"a":'), false, "json truncated")

-- API URL and curl command
eq(SH.search_url({ query = "The Matrix", languages = "en", season = 1, episode = 2 }),
   "https://api.opensubtitles.com/api/v1/subtitles?episode_number=2&languages=en&query=the+matrix&season_number=1", "search_url sorted")
eq(SH.search_url({ hash = "ABCDEF0123456789", languages = "pt-br" }), "https://api.opensubtitles.com/api/v1/subtitles?languages=pt-br&moviehash=abcdef0123456789", "search_url hash")
local cmd = SH.curl_cmd("darwin", { url = "https://x/y?a=b&c=d", key = "K", out_file = "/t/it's.srt", follow = true })
eq(cmd, "curl -s -S --max-time 30 -A 'SubtitleHub v0.2.1' -H 'Api-Key: K' -H 'Accept: application/json' --create-dirs -o '/t/it'\\''s.srt' -L 'https://x/y?a=b&c=d' 2>&1", "curl mac")
cmd = SH.curl_cmd("windows", { url = "https://x/y?a=b&c=d", key = "K", body_file = "C:\\u\\b.json" })
eq(cmd, 'curl.exe -s -S --max-time 30 -A "SubtitleHub v0.2.1" -H "Api-Key: K" -H "Accept: application/json" -H "Content-Type: application/json" --data-binary "@C:\\u\\b.json" "https://x/y?a=b&c=d" 2>&1', "curl windows")

-- search with a fake runner
local fake = '{"total_count":3,"data":[{"id":"1","attributes":{"language":"es","release":"Rel A","download_count":10,"files":[{"file_id":11,"file_name":"a"}]}},'
  .. '{"id":"2","attributes":{"language":"es","release":"Rel B","download_count":5,"moviehash_match":true,"files":[{"file_id":22,"file_name":"b"}]}},'
  .. '{"id":"3","attributes":{"language":"en","release":"Rel C","download_count":99,"files":[{"file_id":33,"file_name":"c"}]}}]}'
local list = SH.search({ query = "x", languages = "es" }, "K", function() return fake end)
eq(#list, 3, "search n"); eq(list[1].file_id, 22, "hash match first"); eq(list[2].file_id, 33, "then downloads"); eq(list[3].file_id, 11, "last")
eq(SH.result_label(list[1]), "* [es] Rel B  (5 dl)", "label")
local none, err = SH.search({ query = "x" }, "K", function() return "" end)
eq(none, nil, "search no answer"); eq(err ~= nil, true, "search no answer message")
none, err = SH.search({ query = "x" }, "K", function() return '{"message":"Invalid API key"}' end)
eq(err, "Invalid API key", "api message")
none, err = SH.search({ query = "x" }, "K", function() return "curl: (6) Could not resolve host" end)
eq(err:find("Unexpected answer") ~= nil, true, "curl error shown")

-- target name never replaces a file
eq(SH.target_name("/v/Movie.mkv", "es", function() return false end), "/v/Movie.es.srt", "target new")
eq(SH.target_name("/v/Movie.mkv", "es", function(p) return p == "/v/Movie.es.srt" end), "/v/Movie.es.2.srt", "target exists")

-- download with a fake runner: first call returns the link, second writes the file
local calls = {}
local target = TMP .. "/sh-dl-test.srt"
os.remove(target)
local msg = SH.download({ file_id = 7 }, target, "K", TMP .. "/sh-body.json", function(c)
  calls[#calls + 1] = c
  if #calls == 1 then return '{"link":"https://dl/x.srt","remaining":98}' end
  local out = io.open(target, "wb"); out:write("1\n00:00:01,000 --> 00:00:02,000\nHi\n"); out:close()
  return ""
end)
eq(msg, "Quota left today: 98", "download msg")
eq(calls[1]:find("--data-binary", 1, true) ~= nil, true, "post body used")
eq(calls[2]:find(" -L ", 1, true) ~= nil and calls[2]:find("https://dl/x.srt", 1, true) ~= nil, true, "link fetched")
os.remove(target)
local m2, e2 = SH.download({ file_id = 7 }, target, "K", TMP .. "/sh-body.json", function() return '{"message":"Your quota will be renewed in 2 hours"}' end)
eq(m2, nil, "download quota"); eq(e2, "Your quota will be renewed in 2 hours", "download quota message")
m2, e2 = SH.download({ file_id = 7 }, target, "K", TMP .. "/sh-body.json", function(c)
  if c:find("data-binary", 1, true) then return '{"link":"https://dl/x.srt"}' end
  local out = io.open(target, "wb"); out:write('{"message":"nope"}'); out:close(); return ""
end)
eq(m2, nil, "download json instead of file"); eq(io.open(target, "rb"), nil, "bad file removed")

-- dialog logic with a fake VLC dialog
local widgets = {}
local function widget(kind)
  local wd = { kind = kind, text = "", items = {}, value = 1, sel = {} }
  function wd:set_text(x) self.text = x end
  function wd:get_text() return self.text end
  function wd:add_value(label, id) self.items[#self.items + 1] = { label, id } end
  function wd:get_value() return self.value, "text" end -- VLC returns the id and the text
  function wd:clear() self.items = {} end
  function wd:get_selection() return self.sel end
  widgets[#widgets + 1] = wd
  return wd
end
local added = {}
local buttons = {}
local video = TMP .. "/sh-video.mkv"
vlc.dialog = function()
  local dlg = {}
  function dlg:add_label(t) local x = widget("label"); x.text = t; return x end
  function dlg:add_text_input(t) local x = widget("input"); x.text = t; return x end
  function dlg:add_dropdown() return widget("dropdown") end
  function dlg:add_list() return widget("list") end
  function dlg:add_button(label, fn) buttons[label] = fn end
  function dlg:update() end
  return dlg
end
vlc.input.item = function() return { uri = function() return "file://" .. video end, name = function() return "sh-video.mkv" end } end
vlc.input.add_subtitle = function(p) added[#added + 1] = p end
vlc.deactivate = function() end
activate()
local function find_label(prefix) for _, wd in ipairs(widgets) do if wd.kind == "label" and wd.text:sub(1, #prefix) == prefix then return wd end end end
eq(find_label("Subtitle Hub v").text, "Subtitle Hub v0.2.1", "version shown")
local title_input, list_widget
for _, wd in ipairs(widgets) do
  if wd.kind == "input" and wd.text == "sh-video" then title_input = wd end
  if wd.kind == "list" then list_widget = wd end
end
eq(title_input ~= nil, true, "title prefilled from file name")
local real_run = SH.run
SH.run = function() return fake end
buttons["Search by name"]()
eq(#list_widget.items, 3, "list filled")
list_widget.sel = { [1] = "x" }
SH.run = function(c)
  if c:find("data-binary", 1, true) then return '{"link":"https://dl/x.srt","remaining":97}' end
  local name = c:match("%-o '([^']+)'")
  if name then local out = io.open(name, "wb"); out:write("1\n00:00:01,000 --> 00:00:02,000\nHi\n"); out:close() end
  return ""
end
buttons["Download selected"]()
eq(added[1], TMP .. "/sh-video.es.srt", "subtitle loaded in VLC")
os.remove(TMP .. "/sh-video.es.srt")
SH.run = real_run

-- hash: 200000 bytes, byte i = (i*7+3) % 256. Expected value from an independent BigInt script in Node.
local tmp = TMP .. "/sh-hash-test.bin"
local out = assert(io.open(tmp, "wb"))
for i = 0, 199999 do out:write(string.char((i * 7 + 3) % 256)) end
out:close()
local h, size = SH.moviehash(tmp)
eq(h, "60a0df1f5fa2cd40", "moviehash"); eq(size, 200000, "size")
local small = TMP .. "/sh-small.bin"
out = assert(io.open(small, "wb")); out:write("abc"); out:close()
eq(SH.moviehash(small), nil, "small file")
eq(SH.moviehash("/nonexistent/file"), nil, "missing file")
os.remove(tmp); os.remove(small)

if fails > 0 then print(fails .. " test(s) failed"); os.exit(1) end
print("all Lua tests passed")
