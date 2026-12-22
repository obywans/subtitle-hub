-- Run: lua extensions/vlc/test.lua   (from the repository root)
-- Tests the helpers and the dialog logic with a fake "vlc" table and a fake network runner.
-- The real API call is in extensions/vlc/live_test.lua (manual).
local TMP = os.getenv("TMPDIR") or "/tmp"
-- The tests run in English whatever the system language is.
local real_getenv = os.getenv
os.getenv = function(k) if k == "LANG" or k == "LC_ALL" or k == "LC_MESSAGES" then return "en_US.UTF-8" end return real_getenv(k) end
vlc = { config = { userdatadir = function() return TMP end, datadir = function() return TMP end }, input = {}, dialog = function() end }
dofile("extensions/vlc/subtitle-hub.lua")

local fails = 0
local function eq(a, b, name)
  if a ~= b then fails = fails + 1; print("FAIL " .. name .. ": got [" .. tostring(a) .. "] expected [" .. tostring(b) .. "]") end
end

-- Release version consistency: the packaged extension must match package.json.
local package_file = assert(io.open("package.json", "rb"))
local package_text = package_file:read("*a")
package_file:close()
local package_version = package_text:match('"version"%s*:%s*"([^"]+)"')
local lock_file = assert(io.open("package-lock.json", "rb"))
local lock_text = lock_file:read("*a")
lock_file:close()
local lock_version = lock_text:match('"version"%s*:%s*"([^"]+)"')
for _, readme in ipairs({ "README.md", "README.es.md" }) do
  local file = assert(io.open(readme, "rb"))
  local text = file:read("*a")
  file:close()
  local shown = text:match("Current version: (%d+%.%d+%.%d+)") or text:match("Versión actual: (%d+%.%d+%.%d+)")
  if shown ~= package_version then
    fails = fails + 1
    print("FAIL " .. readme .. " version: got [" .. tostring(shown) .. "] expected [" .. tostring(package_version) .. "]")
  end
end
if lock_version ~= package_version then
  fails = fails + 1
  print("FAIL package-lock.json version: got [" .. tostring(lock_version) .. "] expected [" .. tostring(package_version) .. "]")
end
local extension_file = assert(io.open("extensions/vlc/subtitle-hub.lua", "rb"))
local extension_text = extension_file:read("*a")
extension_file:close()
local extension_version = extension_text:match('local VERSION = "([^"]+)"')
eq(package_version, extension_version, "package and VLC versions match")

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

-- the subtitle file that the web page should find
eq(SH.pick_sub({ ".", "..", "Movie.mkv", "Movie.en.srt", "Movie.es.srt", "Other.srt" }, "Movie", "es"), "Movie.en.srt", "pick: English, not the target language")
eq(SH.pick_sub({ "Movie.es.srt" }, "Movie", "es"), nil, "pick: only the target language exists")
eq(SH.pick_sub({ "Movie.fr.srt", "Movie.ro.srt" }, "Movie", "es"), "Movie.fr.srt", "pick: first other language")
eq(SH.pick_sub({ "Movie.mkv", "Movie.nfo" }, "Movie", ""), nil, "pick: no subtitle")
eq(SH.pick_sub(nil, "Movie", "es"), nil, "pick: no list")
eq(SH.pick_sub({ "Movie 2.en.srt", "Movies.srt" }, "Movie", ""), nil, "pick: another movie with a similar name")
eq(SH.build_url("https://u/", { name = "a.mkv", sub = "a.en.srt" }), "https://u/#/vlc?name=a.mkv&sub=a.en.srt", "sub in the address")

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
eq(cmd, "curl -s -S --max-time 30 -A 'SubtitleHub v" .. extension_version .. "' -H 'Api-Key: K' -H 'Accept: application/json' --create-dirs -o '/t/it'\\''s.srt' -L 'https://x/y?a=b&c=d' 2>&1", "curl mac")
cmd = SH.curl_cmd("windows", { url = "https://x/y?a=b&c=d", key = "K", body_file = "C:\\u\\b.json" })
eq(cmd, 'curl.exe -s -S --max-time 30 -A "SubtitleHub v' .. extension_version .. '" -H "Api-Key: K" -H "Accept: application/json" -H "Content-Type: application/json" --data-binary "@C:\\u\\b.json" "https://x/y?a=b&c=d" 2>&1', "curl windows")

-- search with a fake runner
local fake = '{"total_count":3,"data":[{"id":"1","attributes":{"language":"es","release":"Rel A","download_count":10,"files":[{"file_id":11,"file_name":"a"}]}},'
  .. '{"id":"2","attributes":{"language":"es","release":"Rel B","download_count":5,"moviehash_match":true,"files":[{"file_id":22,"file_name":"b"}]}},'
  .. '{"id":"3","attributes":{"language":"en","release":"Rel C","download_count":99,"files":[{"file_id":33,"file_name":"c"}]}}]}'
local list = SH.search({ query = "x", languages = "es" }, "K", function() return fake end)
eq(#list, 3, "search n"); eq(list[1].file_id, 22, "hash match first"); eq(list[2].file_id, 33, "then downloads"); eq(list[3].file_id, 11, "last")
eq(SH.result_label(list[1]), "OS * [es] Rel B  (5 dl)", "label")
local none, err = SH.search({ query = "x" }, "K", function() return "" end)
eq(none, nil, "search no answer"); eq(err ~= nil, true, "search no answer message")
none, err = SH.search({ query = "x" }, "K", function() return '{"message":"Invalid API key"}' end)
eq(err, "Invalid API key", "api message")
none, err = SH.search({ query = "x" }, "K", function() return "curl: (6) Could not resolve host" end)
eq(err:find("Unexpected answer") ~= nil, true, "curl error shown")

-- JSON output, locale, language priority
eq(SH.json_str('a"b\\c' .. "\n"), '"a\\"b\\\\c\\n"', "json_str")
eq(SH.locale_lang(function(k) return k == "LANG" and "es_ES.UTF-8" or nil end), "es", "locale es")
eq(SH.locale_lang(function(k) return k == "LANG" and "pt_BR.UTF-8" or nil end), "pt-br", "locale pt-br")
eq(SH.locale_lang(function(k) return k == "LC_ALL" and "xx_XX" or nil end), nil, "locale unknown")
eq(SH.locale_lang(function() return nil end), nil, "locale none")
local pl = SH.pref_list({ lang = "es", lang2 = "en", lang3 = "es" })
eq(#pl, 2, "pref list no repeats"); eq(pl[1], "es", "pref 1"); eq(pl[2], "en", "pref 2")
local ranked = SH.search({ query = "x" }, "K", function() return '{"data":[{"id":"1","attributes":{"language":"en","release":"E","download_count":999,"files":[{"file_id":1}]}},{"id":"2","attributes":{"language":"es","release":"S","download_count":1,"files":[{"file_id":2}]}}]}' end, { "es", "en" })
eq(ranked[1].file_id, 2, "language priority beats downloads")

-- quality marks in the label
local q = SH.search({ query = "x" }, "K", function() return '{"data":[{"id":"1","attributes":{"language":"es","release":"Rel","download_count":3,"from_trusted":true,"hd":true,"hearing_impaired":true,"ai_translated":true,"machine_translated":true,"ratings":8.25,"moviehash_match":true,"files":[{"file_id":1}]}}]}' end)
eq(SH.result_label(q[1]), "OS * T HD HI AI MT [es] Rel  (3 dl, 8.2/10)", "label marks")

-- login and token
local lcmd
local ok = SH.login("user", 'pa"ss', "K", TMP .. "/sh-login.json", function(c) lcmd = c; return '{"token":"TOK","base_url":"vip-api.opensubtitles.com"}' end)
eq(ok, true, "login ok"); eq(SH.session.token, "TOK", "token kept"); eq(SH.session.base, "https://vip-api.opensubtitles.com/api/v1", "vip base")
eq(SH.curl_cmd("darwin", { url = "u", token = "TOK" }):find("Authorization: Bearer TOK", 1, true) ~= nil, true, "bearer header")
local bad, why = SH.login("u", "p", "K", TMP .. "/sh-login.json", function() return '{"message":"Error, invalid username/password"}' end)
eq(bad, nil, "login fail"); eq(why, "Error, invalid username/password", "login message")
SH.session.token = nil; SH.session.base = "https://api.opensubtitles.com/api/v1"

-- GuessIt
local g = SH.guessit("The.Show.S02E05.mkv", "K", function(c) eq(c:find("utilities/guessit?api_key=", 1, true) ~= nil and c:find("&filename=The.Show.S02E05.mkv", 1, true) ~= nil, true, "guessit url"); return '{"title":"The Show","season":2,"episode":5,"year":2020}' end)
eq(g.title, "The Show", "guessit title"); eq(g.season, 2, "guessit season"); eq(g.episode, 5, "guessit episode")
eq(SH.guessit("x.mkv", "K", function() return "" end), nil, "guessit offline")

-- remove tags
local tf = TMP .. "/sh-tags.srt"
local tfh = io.open(tf, "wb"); tfh:write("1\n00:00:01,000 --> 00:00:02,000\n<i>Hi</i> {\\an8}there\n"); tfh:close()
eq(SH.clean_tags(tf), true, "clean_tags ok")
tfh = io.open(tf, "rb"); local cleaned = tfh:read("*a"); tfh:close(); os.remove(tf)
eq(cleaned, "1\n00:00:01,000 --> 00:00:02,000\nHi there\n", "tags removed")

-- Gestdown (TV series, no account)
local gd_calls = {}
local function gd_runner(c)
  gd_calls[#gd_calls + 1] = c
  if c:find("/shows/search/", 1, true) then return '{"shows":[{"id":"S1","name":"The Office (UK)"},{"id":"S2","name":"The Office (US)"}]}' end
  if c:find("/subtitles/get/S1/1/2/Spanish", 1, true) then
    return '{"matchingSubtitles":[{"subtitleId":"X1","version":"720p-CtrlHD","hearingImpaired":false,"hd":true,"corrected":true,"downloadCount":50,"downloadUri":"/subtitles/download/X1"}]}'
  end
  if c:find("/subtitles/get/", 1, true) then return "Too Many Requests" end
  return ""
end
local gl, gnote = SH.gd_search({ query = "The Office (UK)", season = 1, episode = 2 }, { "es", "en", "es" }, gd_runner)
eq(#gl, 1, "gd results"); eq(gl[1].provider, "gestdown", "gd provider"); eq(gl[1].lang, "es", "gd lang code"); eq(gl[1].hd, true, "gd hd"); eq(gl[1].trusted, true, "gd corrected is trusted")
eq(gnote, "Gestdown: Too Many Requests", "gd rate limit note")
eq(SH.result_label(gl[1]), "GD T HD [es] 720p-CtrlHD  (50 dl)", "gd label")
local variant_urls = {}
local vs = SH.gd_search({ query = "The Office UK", season = 1, episode = 2 }, { "es" }, function(c)
  variant_urls[#variant_urls + 1] = c
  if c:find("/shows/search/The%%20Office%%20%%28UK%%29") or c:find("/shows/search/The%%20Office%%20%%28UK%%29", 1, true) then return '{"shows":[{"id":"S1","name":"The Office (UK)"}]}' end
  if c:find("/subtitles/get/S1/1/2/Spanish", 1, true) then return '{"matchingSubtitles":[{"subtitleId":"Y","version":"v","downloadUri":"/subtitles/download/Y"}]}' end
  return "Couldn't find show"
end)
eq(#vs, 1, "gd finds The Office (UK) from The Office UK"); eq(#variant_urls >= 3, true, "gd tried the plain title first")
local empty_first = SH.gd_search({ query = "The Office UK", season = 1, episode = 2 }, { "es" }, function(c)
  if c:find("/shows/search/The%20Office%20UK", 1, true) then return "" end -- VLC stream: 404 gives no body
  if c:find("/shows/search/The%20Office%20%28UK%29", 1, true) then return '{"shows":[{"id":"S1","name":"The Office (UK)"}]}' end
  if c:find("/subtitles/get/S1/1/2/Spanish", 1, true) then return '{"matchingSubtitles":[{"subtitleId":"Z","version":"v","downloadUri":"/subtitles/download/Z"}]}' end
  return ""
end)
eq(#empty_first, 1, "gd: an empty answer for the first name tries the next one")
local no_s, no_note = SH.gd_search({ query = "Movie" }, { "es" }, gd_runner)
eq(#no_s, 0, "gd skips movies"); eq(no_note, nil, "gd silent for movies")
local half_s, half_note = SH.gd_search({ query = "Show", season = 2 }, { "es" }, gd_runner)
eq(#half_s, 0, "gd needs episode too"); eq(half_note, "Gestdown needs both season and episode.", "gd half note")
local gtarget = TMP .. "/sh-gd.srt"
os.remove(gtarget)
local gmsg = SH.download(gl[1], gtarget, nil, TMP .. "/x.json", function(c)
  eq(c:find("https://api.gestdown.info/subtitles/download/X1", 1, true) ~= nil, true, "gd download url")
  local out = io.open(gtarget, "wb"); out:write("1\n00:00:01,000 --> 00:00:02,000\nHola\n"); out:close(); return ""
end)
eq(gmsg, "Downloaded from Gestdown (Addic7ed)", "gd download ok")
os.remove(gtarget)
local gbad = SH.download(gl[1], gtarget, nil, TMP .. "/x.json", function() local out = io.open(gtarget, "wb"); out:write("Too Many Requests"); out:close(); return "" end)
eq(gbad, nil, "gd limit page rejected"); eq(io.open(gtarget, "rb"), nil, "gd bad file removed")

-- Gestdown language names (issue #2). Checked against the Gestdown API on 2026-12-22:
-- English, French, Italian, Portuguese (Brazilian), Dutch, Swedish and Hebrew return
-- subtitles with these exact names. The API gives no validity answer for the other
-- names (any string returns an empty list), so they stay as the standard English names.
local gd_count = 0
for _ in pairs(SH.GD_LANG) do gd_count = gd_count + 1 end
eq(gd_count, 23, "gd lang count")
local gd_expected = {
  ["en"] = "English", ["es"] = "Spanish", ["fr"] = "French", ["de"] = "German", ["it"] = "Italian",
  ["pt-pt"] = "Portuguese", ["pt-br"] = "Portuguese (Brazilian)", ["ro"] = "Romanian", ["ru"] = "Russian",
  ["nl"] = "Dutch", ["pl"] = "Polish", ["tr"] = "Turkish", ["ar"] = "Arabic", ["zh-cn"] = "Chinese (Simplified)",
  ["ja"] = "Japanese", ["ko"] = "Korean", ["sv"] = "Swedish", ["el"] = "Greek", ["he"] = "Hebrew",
  ["hu"] = "Hungarian", ["cs"] = "Czech", ["uk"] = "Ukrainian", ["bg"] = "Bulgarian",
}
local gd_wrong = 0
for code, name in pairs(gd_expected) do
  if SH.GD_LANG[code] ~= name then gd_wrong = gd_wrong + 1 end
end
local gd_extra = 0
for code in pairs(SH.GD_LANG) do if not gd_expected[code] then gd_extra = gd_extra + 1 end end
eq(gd_wrong, 0, "gd lang names match the checked table"); eq(gd_extra, 0, "gd lang table has no extra codes")
local gd_urls = {}
local gd_fr = SH.gd_search({ query = "The Office (UK)", season = 1, episode = 2 }, { "fr", "pt-br", "zh-cn" }, function(c)
  gd_urls[#gd_urls + 1] = c
  if c:find("/shows/search/", 1, true) then return '{"shows":[{"id":"S1","name":"The Office (UK)"}]}' end
  return '{"matchingSubtitles":[{"subtitleId":"F","version":"v","downloadUri":"/subtitles/download/F"}]}'
end)
eq(#gd_fr, 3, "gd three languages")
eq(gd_urls[2]:find("/subtitles/get/S1/1/2/French", 1, true) ~= nil, true, "gd url uses French")
eq(gd_urls[3]:find("/subtitles/get/S1/1/2/Portuguese%20%28Brazilian%29", 1, true) ~= nil, true, "gd url encodes Portuguese (Brazilian)")
eq(gd_urls[4]:find("/subtitles/get/S1/1/2/Chinese%20%28Simplified%29", 1, true) ~= nil, true, "gd url encodes Chinese (Simplified)")

-- YTS-Subs (movies, no account)
eq(SH.b64decode("aGVsbG8="), "hello", "b64 padded"); eq(SH.b64decode("aGVsbG8gd29ybGQ"), "hello world", "b64 no padding")
eq(SH.b64decode("aHR0cHM6Ly94LnppcA=="), "https://x.zip", "b64 url")
local yts_search_html = '<a href="/movie-imdb/tt111" itemprop="url"><img></a><a href="/movie-imdb/tt111">\n<div class="col-xs-12"><h3 class="media-heading" itemprop="name">The Matrix Resurrections</h3></div></a>'
  .. '<a href="/movie-imdb/tt222" itemprop="url"><img></a><a href="/movie-imdb/tt222">\n<div class="col-xs-12"><h3 class="media-heading" itemprop="name">The Matrix</h3></div></a>'
local yts_movie_html = '<table><tr data-id="1" class="high-rating"><td class="rating-cell"><span class="label label-success">2</span></td><td class="flag-cell"><span class="flag flag-es"></span><span class="sub-lang">Spanish</span></td><td><a href="/subtitles/the-matrix-1999-spanish-yify-5"><span class="text-muted">subtitle</span> The Matrix</a></td><td class="uploader-cell">Ana</td></tr>'
  .. '<tr data-id="2"><td class="rating-cell"><span class="label ">0</span></td><td class="flag-cell"><span class="sub-lang">Arabic</span></td><td><a href="/subtitles/the-matrix-1999-arabic-yify-6"><span class="text-muted">subtitle</span> The Matrix</a></td><td class="uploader-cell">Nader</td></tr></table>'
local yts_urls = {}
local ys, ynote = SH.yts_search({ query = "The Matrix" }, { "es" }, function(c)
  yts_urls[#yts_urls + 1] = c
  if c:find("/search/", 1, true) then return yts_search_html end
  if c:find("/movie-imdb/tt222", 1, true) then return yts_movie_html end
  return ""
end)
eq(#ys, 1, "yts one Spanish result"); eq(ys[1].provider, "yts", "yts provider"); eq(ys[1].lang, "es", "yts lang"); eq(ys[1].rating, 2, "yts rating")
eq(ys[1].release, "The Matrix - Ana", "yts release"); eq(ys[1].slug, "the-matrix-1999-spanish-yify-5", "yts slug")
eq(yts_urls[2]:find("/movie-imdb/tt222", 1, true) ~= nil, true, "yts picked the exact title, not the first hit")
eq(SH.result_label(ys[1]), "YT [es] The Matrix - Ana  (0 dl, 2.0/10)", "yts label")
local ytv = SH.yts_search({ query = "The Office", season = 1, episode = 1 }, { "es" }, function() error("must not run for series") end)
eq(#ytv, 0, "yts skips series")
-- ZIP reader in plain Lua (no program started)
local gen = dofile("extensions/vlc/test-fixtures/gen.lua")
local function slurp(p) local f = assert(io.open(p, "rb")); local d = f:read("*a"); f:close(); return d end
local zdef, zsto = slurp("extensions/vlc/test-fixtures/sample.zip"), slurp("extensions/vlc/test-fixtures/stored.zip")
local zname, zdata = SH.zip_first_srt(zdef)
eq(zname, "sample.srt", "zip name"); eq(zdata, gen.srt(1500), "inflate gives the exact text (deflate, dynamic blocks)")
local sname, sdata = SH.zip_first_srt(zsto)
eq(sname, "small.srt", "stored zip name"); eq(sdata, gen.srt(3), "stored entry")
local bad, why = SH.zip_first_srt("not a zip at all"); eq(bad, nil, "not a zip"); eq(why, "Not a ZIP file.", "not a zip message")
local cut, cwhy = SH.zip_first_srt(zdef:sub(1, 5000) .. zdef:sub(-200)); eq(cut, nil, "damaged zip does not crash")
eq(SH.inflate("\1\5\0\250\255hello", 1), "hello", "inflate stored block")

-- YTS download: page -> data-link -> ZIP bytes -> .srt, with no program
local ytarget = TMP .. "/sh-yts.srt"
os.remove(ytarget)
local zip_url_seen = false
local ymsg, yerr = SH.yts_download(ys[1], ytarget, function(c)
  if c:find("/subtitles/the-matrix-1999-spanish-yify-5", 1, true) then return '<a id="btn-download-subtitle" data-link="' .. "aHR0cHM6Ly9zdWJ0aXRsZXMueXRzLXN1YnMuY29tL3N1YnRpdGxlcy94LnppcA==" .. '">' end
  if c:find("https://subtitles.yts-subs.com/subtitles/x.zip", 1, true) then zip_url_seen = true; return zdef end
  return ""
end)
eq(ymsg, "Downloaded from YTS-Subs", "yts download ok"); eq(yerr, nil, "yts no error"); eq(zip_url_seen, true, "zip fetched")
eq(slurp(ytarget), gen.srt(1500), "yts file written")
os.remove(ytarget)
local bad1, e1 = SH.yts_download(ys[1], ytarget, function() return "<html>no link</html>" end)
eq(bad1, nil, "yts no link"); eq(e1, "YTS-Subs: no download link found.", "yts no link message")
local evil = SH.yts_download(ys[1], ytarget, function(c) if c:find("/subtitles/", 1, true) then return '<a data-link="' .. "aHR0cHM6Ly9ldmlsLmV4YW1wbGUvJDtybSAteC56aXA=" .. '">' end return "" end)
eq(evil, nil, "yts rejects foreign or odd download hosts")
local notzip = SH.yts_download(ys[1], ytarget, function(c) if c:find("/subtitles/the-matrix", 1, true) then return '<a data-link="' .. "aHR0cHM6Ly9zdWJ0aXRsZXMueXRzLXN1YnMuY29tL3N1YnRpdGxlcy94LnppcA==" .. '">' end return "<html>blocked</html>" end)
eq(notzip, nil, "yts: html instead of zip")

-- no console window: with VLC's own stream, no program is started
do
  local real_stream, real_run2 = vlc.stream, SH.run
  local urls = {}
  vlc.stream = function(url)
    urls[#urls + 1] = url
    if url:find("/missing", 1, true) then return nil, "Error when opening stream" end
    local chunks = { "ab", "cd", 0 } -- VLC may answer 0 at the end
    local i = 0
    return { read = function(self, n) i = i + 1; return chunks[i] end }
  end
  SH.run = function() error("a program must not be started") end
  eq(SH.get("https://x/y"), "abcd", "get through vlc.stream, end marked by 0")
  eq(SH.get("https://x/missing"), nil, "get: stream error gives nil")
  local gf = TMP .. "/sh-stream-file.txt"
  eq(SH.get_file("https://x/y", gf), true, "get_file through vlc.stream"); eq(slurp(gf), "abcd", "get_file content"); os.remove(gf)
  local g2, g2err = SH.get_file("https://x/missing", gf); eq(g2, nil, "get_file error")
  local up2 = SH.check_update(nil, "0.0.1")
  eq(up2, nil, "check_update uses the stream (answer is not JSON here)")
  vlc.stream, SH.run = real_stream, real_run2
end

-- one list from several sources
local both_runner = function(c)
  if c:find("api.gestdown.info", 1, true) then return gd_runner(c) end
  return '{"data":[{"id":"1","attributes":{"language":"es","release":"OS Rel","download_count":5,"files":[{"file_id":1}]}}]}'
end
local all, notes = SH.search_all({ query = "The Office (UK)", season = 1, episode = 2, languages = "es,en" }, { prefs = { "es", "en" }, runner = both_runner })
eq(#all, 2, "both sources"); eq(all[1].provider, "gestdown", "more downloads first (50 > 5)"); eq(all[2].provider, "opensubtitles", "os second")
local only_os = SH.search_all({ query = "x", season = 1, episode = 2 }, { prefs = { "es" }, runner = both_runner, sources = { opensubtitles = true, gestdown = false } })
eq(#only_os, 1, "gestdown off")
local hash_only = SH.search_all({ hash = "ab", languages = "es" }, { prefs = { "es" }, runner = function(c) if c:find("gestdown", 1, true) then error("gestdown must not run for hash") end return both_runner(c) end })
eq(#hash_only, 1, "hash search skips gestdown")

-- target name never replaces a file
eq(SH.target_name("/v/Movie.mkv", "es", function() return false end), "/v/Movie.es.srt", "target new")
eq(SH.target_name("/v/Movie.mkv", "es", function(p) return p == "/v/Movie.es.srt" end), "/v/Movie.es.2.srt", "target exists")
eq(SH.target_name("/v/Movie.mkv", "es", function() return false end, false), "/v/Movie.srt", "target without language code")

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

-- self update: versions, check, install with checks
eq(SH.version_newer("0.11.0", "0.9.2"), true, "0.11.0 newer than 0.9.2"); eq(SH.version_newer("0.11.0", "0.11.0"), false, "same version"); eq(SH.version_newer("0.5.9", "0.11.0"), false, "older")
eq(SH.version_newer("1.0.0", "0.99.99"), true, "major")
local up = SH.check_update(function(c) eq(c:find("api.github.com/repos/obywans/subtitle-hub/releases/latest", 1, true) ~= nil, true, "release url"); return '{"tag_name":"v9.9.9","html_url":"https://github.com/obywans/subtitle-hub/releases/tag/v9.9.9"}' end)
eq(up.version, "9.9.9", "update found"); eq(up.tag, "v9.9.9", "tag")
eq(SH.check_update(function() return '{"tag_name":"v0.0.1"}' end), nil, "no update when older")
local noup, nerr = SH.check_update(function() return "" end)
eq(noup, nil, "offline: no update"); eq(nerr, "no answer", "offline message")
eq(SH.check_update(function() return '{"message":"rate limit"}' end), nil, "api error: no update")
eq(SH.check_update(function() return '{"tag_name":"nightly"}' end), nil, "odd tag ignored")
local good = 'local VERSION = "9.9.9"\nfunction descriptor() return {} end\n' .. string.rep("-- padding line\n", 400)
local selfp, tmpf = TMP .. "/sh-self.lua", TMP .. "/sh-self-new.lua"
local function writer(text) return function(c) local o = io.open(c:match("%-o '([^']+)'"), "wb"); o:write(text); o:close(); return "" end end
local oldf = io.open(selfp, "wb"); oldf:write("old"); oldf:close()
eq(SH.install_update({ version = "9.9.9", tag = "v9.9.9" }, selfp, tmpf, writer(good)), true, "install ok")
local nf = io.open(selfp, "rb"); eq(nf:read("*a"), good, "file replaced"); nf:close()
local bf = io.open(selfp .. ".bak", "rb"); eq(bf and bf:read("*a"), "old", "backup kept"); if bf then bf:close() end
local r1, e1 = SH.install_update({ version = "9.9.8", tag = "v9.9.8" }, selfp, tmpf, writer(good)); eq(r1, nil, "wrong version rejected"); eq(e1, "The downloaded file has another version.", "wrong version message")
local r2, e2 = SH.install_update({ version = "9.9.9", tag = "v9.9.9" }, selfp, tmpf, writer("<html>404</html>")); eq(r2, nil, "html rejected"); eq(e2, "The downloaded file is not the extension.", "html message")
local broken = 'local VERSION = "9.9.9"\nfunction descriptor() return {} end\nlocal = = =\n' .. string.rep("-- padding line\n", 400)
local r3, e3 = SH.install_update({ version = "9.9.9", tag = "v9.9.9" }, selfp, tmpf, writer(broken)); eq(r3, nil, "syntax error rejected"); eq(e3:find("has an error") ~= nil, true, "syntax message")
local r4 = SH.install_update({ version = "9.9.9", tag = "../evil" }, selfp, tmpf, writer(good)); eq(r4, nil, "bad tag rejected")
local nf2 = io.open(selfp, "rb"); eq(nf2:read("*a"), good, "bad updates leave the file alone"); nf2:close()
os.remove(selfp); os.remove(selfp .. ".bak")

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
local dialog_titles = {}
vlc.dialog = function(title)
  dialog_titles[#dialog_titles + 1] = title
  local dlg = {}
  function dlg:add_label(t) local x = widget("label"); x.text = t; return x end
  function dlg:add_text_input(t) local x = widget("input"); x.text = t; return x end
  function dlg:add_dropdown() return widget("dropdown") end
  function dlg:add_list() return widget("list") end
  function dlg:add_button(label, fn) buttons[label] = fn end
  function dlg:update() end
  function dlg:delete() end
  return dlg
end
vlc.input.item = function() return { uri = function() return "file://" .. video end, name = function() return "sh-video.mkv" end } end
vlc.input.add_subtitle = function(p) added[#added + 1] = p end
vlc.deactivate = function() end
os.remove(TMP .. "/subtitle-hub.conf")
do -- the video exists with 200000 bytes, so the hash works
  local vf = assert(io.open(video, "wb"))
  for i = 0, 199999 do vf:write(string.char((i * 7 + 3) % 256)) end
  vf:close()
end
local real_run = SH.run
SH.run = function() return "" end -- no network at start (update check)
activate()
local function plain(t) return (t:gsub("<[^>]+>", "")) end -- skin colors are HTML in labels
local function find_label(prefix) for _, wd in ipairs(widgets) do if wd.kind == "label" and plain(wd.text):sub(1, #prefix) == prefix then return wd end end end
eq(plain(find_label("Dedicated").text):find("Obi-Wan Kenobi", 1, true) ~= nil, true, "the dedication to Obi-Wan Kenobi is in the window (default skin)")
eq(plain(find_label("SubtitleHub V").text), "SubtitleHub V" .. extension_version .. " - free and open, no sign-up, no ads", "version shown")
local title_input, list_widget
for _, wd in ipairs(widgets) do
  if wd.kind == "input" and wd.text == "sh-video" then title_input = wd end
  if wd.kind == "list" then list_widget = wd end
end
eq(title_input ~= nil, true, "title prefilled from file name")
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
-- hash search finds nothing, so the extension falls back to the name
local hash_seen, name_seen = false, false
SH.run = function(c)
  if c:find("moviehash=60a0df1f5fa2cd40", 1, true) then hash_seen = true; return '{"total_count":0,"data":[]}' end
  if c:find("guessit", 1, true) then return "" end
  name_seen = true
  return fake
end
buttons["Search by hash"]()
eq(hash_seen, true, "hash search ran"); eq(name_seen, true, "fell back to name search"); eq(#list_widget.items, 3, "fallback results shown")
list_widget.sel = { [1] = "x" }
SH.run = function(c)
  if c:find("data-binary", 1, true) then return '{"link":"https://dl/x.srt","remaining":97}' end
  local name = c:match("%-o '([^']+)'")
  if name then local out = io.open(name, "wb"); out:write("1\n00:00:01,000 --> 00:00:02,000\nHi\n"); out:close() end
  return ""
end
buttons["Download selected"]()
eq(added[1], TMP .. "/sh-video.en.srt", "subtitle loaded in VLC (first language wins)")
os.remove(TMP .. "/sh-video.en.srt")
os.remove(TMP .. "/subtitle-hub.conf")
os.remove(video)
SH.run = real_run

-- interface languages: Spanish and Romanian
eq(SH.ui_from_locale(function(k) return k == "LANG" and "es_ES.UTF-8" or nil end), "es", "ui es"); eq(SH.ui_from_locale(function(k) return k == "LANG" and "ro_RO.UTF-8" or nil end), "ro", "ui ro")
eq(SH.ui_from_locale(function() return nil end), "en", "ui default en"); eq(SH.ui_from_locale(function(k) return k == "LANG" and "de_DE" or nil end), "en", "ui other = en")
local function keys_of(tb) local k = {}; for key in pairs(tb) do k[#k + 1] = key end; table.sort(k); return table.concat(k, "\1") end
eq(keys_of(SH.TR.es), keys_of(SH.TR.ro), "Spanish and Romanian have the same texts")
SH.set_ui({ ui = "es" }); eq(SH.T("Settings"), "Ajustes", "es text"); eq(SH.T("Unknown text"), "Unknown text", "unknown text stays English")
SH.set_ui({ ui = "ro" }); eq(SH.T("Settings"), "Setări", "ro text"); eq(SH.T("Load subtitle"), "Încarcă subtitrarea", "ro load button")
-- The Subtitle DB
do
  local urls = {}
  local tl2, tnote = SH.ts_search({ query = "Breaking Bad", season = 1, episode = 2 }, { "en", "pt-br" }, function(c)
    urls[#urls + 1] = c
    return '{"subtitles":{"total":3,"items":[{"id":11,"language":"pb","format":"srt","release_name":"BB.S01E02","hearing_impaired":true,"ai_transcribed":false},{"id":12,"language":"en","format":"sub"},{"id":"x","language":"en","format":"srt"}]}}'
  end)
  eq(#tl2, 1, "tsdb: only numeric ids and srt")
  eq(tl2[1].lang, "pt-br", "tsdb: language code mapped back")
  eq(tl2[1].hi, true, "tsdb: hearing impaired")
  eq(SH.result_label(tl2[1]):sub(1, 3), "TS ", "tsdb: label code")
  eq(urls[1]:find("S01E02", 1, true) ~= nil and urls[1]:find("lang=en,pb", 1, true) ~= nil and urls[1]:find("type=tv", 1, true) ~= nil, true, "tsdb: search url")
  local none, nn = SH.ts_search({ query = "x", hash = "abc" }, { "en" }, function() error("no call") end)
  eq(#none, 0, "tsdb: no hash search")
  local bad, bnote = SH.ts_search({ query = "x" }, { "en" }, function() return "" end)
  eq(#bad == 0 and bnote ~= nil, true, "tsdb: empty answer gives a note")
  local tgt = TMP .. "/ts-test.srt"
  os.remove(tgt)
  local msg = SH.ts_download({ id = 11 }, tgt, function(c)
    local f = io.open(tgt, "wb"); f:write("1\n00:00:01,000 --> 00:00:02,000\nHi\n"); f:close(); return ""
  end)
  eq(msg, "Downloaded from The Subtitle DB", "tsdb: download")
  os.remove(tgt)
  local m2, e2 = SH.ts_download({ id = "../x" }, tgt, function() return "" end)
  eq(m2, nil, "tsdb: bad id refused")
end
SH.set_ui({ ui = "es" }); eq(SH.T("Test login"), "Probar usuario y contraseña", "es test login"); eq(SH.T("Check for updates now"), "Buscar actualización ahora", "es update button")
SH.set_ui({ ui = "ro" }); eq(SH.T("Check for updates now"), "Caută actualizare acum", "ro update button")
SH.set_ui({ ui = "en" }); eq(SH.T("Settings"), "Settings", "en text")
for lang, tb in pairs(SH.TR) do for _, l in ipairs(SH.LANGS) do eq(tb[l[2]] ~= nil, true, lang .. " has the language name " .. l[2]) end end
-- skins: film lines only in the Star Wars skin
SH.set_ui({ ui = "en", skin = "starwars" })
eq(SH.Q("May the Force be with you."), "May the Force be with you.", "starwars: the line"); eq(SH.QS("May the Force be with you."), " May the Force be with you.", "starwars: the line after a space")
SH.set_ui({ ui = "es", skin = "starwars" }); eq(SH.Q("May the Force be with you."), "Que la Fuerza te acompañe.", "starwars in Spanish")
SH.set_ui({ ui = "ro", skin = "starwars" }); eq(SH.Q("May the Force be with you."), "Fie ca Forța să fie cu tine.", "starwars in Romanian")
SH.set_ui({ ui = "en", skin = "obiwan" })
eq(SH.Q("May the Force be with you."), "The Force will be with you. Always.", "obiwan: his line for success"); eq(SH.Q("A new hope!"), "Hello there!", "obiwan: Hello there!")
eq(SH.Q("These aren't the droids you're looking for."), "These aren't the droids you're looking for.", "obiwan: the droids line is his"); eq(SH.QS("May the Force be with you."), " The Force will be with you. Always.", "obiwan: after a space")
SH.set_ui({ ui = "es", skin = "obiwan" }); eq(SH.Q("May the Force be with you."), "La Fuerza estará contigo. Siempre.", "obiwan in Spanish")
SH.set_ui({ ui = "ro", skin = "obiwan" }); eq(SH.Q("May the Force be with you."), "Forța va fi cu tine. Mereu.", "obiwan in Romanian")
SH.set_ui({ ui = "en", skin = "classic" })
eq(SH.Q("May the Force be with you."), "", "classic: no line"); eq(SH.QS("May the Force be with you."), "", "classic: no line after a space")
SH.set_ui({ ui = "en" }); eq(SH.Q("A new hope!"), "Hello there!", "no skin set means the Obi-Wan skin")
local rcs = SH.load_conf(); eq(rcs.skin, "obiwan", "default skin is the Obi-Wan skin")
rcs.skin = "classic"; SH.save_conf(rcs); eq(SH.load_conf().skin, "classic", "skin survives save and load"); os.remove(TMP .. "/subtitle-hub.conf")
-- every movie line exists in Spanish and Romanian
for _, key in ipairs({ "May the Force be with you.", "I have a bad feeling about this. ", "These aren't the droids you're looking for.", "A new hope!", " The Force is strong with this one.", "The Force will be with you. Always.", "Dedicated to the master, Obi-Wan Kenobi. Hello there!" }) do
  eq(SH.TR.es[key] ~= nil and SH.TR.ro[key] ~= nil, true, "line translated: " .. key)
end
SH.set_ui({ ui = "en", skin = "starwars" })

-- the window follows the language of the settings
os.remove(TMP .. "/subtitle-hub.conf")
local cfu = io.open(TMP .. "/subtitle-hub.conf", "w"); cfu:write("ui=ro\nautoupdate=no\n"); cfu:close()
buttons = {}
activate()
eq(buttons["Încarcă subtitrarea"] ~= nil, true, "Romanian window has the Romanian button"); eq(buttons["Load subtitle"], nil, "no English button in the Romanian window")
cfu = io.open(TMP .. "/subtitle-hub.conf", "w"); cfu:write("ui=es\nautoupdate=no\n"); cfu:close()
buttons = {}
activate()
eq(buttons["Cargar subtítulo"] ~= nil, true, "Spanish window has the Spanish button")
os.remove(TMP .. "/subtitle-hub.conf")
SH.set_ui({ ui = "en" })
buttons = {}
activate()

-- the real location of the script, and the restart command
local sp = SH.self_path()
eq(sp:match("subtitle%-hub%.lua$") ~= nil and SH.file_exists(sp), true, "self_path points to this script")
local real_exec, exec_cmds = os.execute, {}
os.execute = function(c) exec_cmds[#exec_cmds + 1] = c; return 0 end
local fakevlc = TMP .. "/sh-fakevlc" -- on Windows this is a folder; here the "\\vlc.exe" part makes a plain file name
local ex = io.open(fakevlc .. "\\vlc.exe", "wb"); ex:write("x"); ex:close()
local userd = TMP .. "/sh-ud" -- the ".bat" part below becomes a plain file name in TMP
local okw, whyw = SH.restart_vlc("windows", fakevlc, userd)
eq(okw, true, "windows restart started")
local batf = io.open(userd .. "\\subtitle-hub-restart.bat", "rb")
local bat_text = batf and batf:read("*a") or ""; if batf then batf:close() end
eq(bat_text:find('start "" "' .. fakevlc .. '\\vlc.exe"', 1, true) ~= nil, true, "bat starts vlc.exe"); eq(bat_text:find("ping -n 4", 1, true) ~= nil, true, "bat waits")
eq(exec_cmds[#exec_cmds]:find("taskkill /F /IM vlc.exe", 1, true) ~= nil, true, "windows closes vlc")
local nowin, nowhy = SH.restart_vlc("windows", TMP .. "/no-such-dir", userd); eq(nowin, nil, "no vlc.exe: no restart"); eq(nowhy, "vlc.exe not found", "no vlc.exe message")
SH.restart_vlc("darwin", "/x", TMP); eq(exec_cmds[#exec_cmds]:find("open -a VLC", 1, true) ~= nil and exec_cmds[#exec_cmds]:find('tell application "VLC" to quit', 1, true) ~= nil, true, "mac restart")
SH.restart_vlc("linux", "/x", TMP); eq(exec_cmds[#exec_cmds]:find("pkill -x vlc", 1, true) ~= nil, true, "linux restart")
os.execute = real_exec
os.remove(userd .. "\\subtitle-hub-restart.bat"); os.remove(fakevlc .. "\\vlc.exe")

-- update window at start
os.remove(TMP .. "/subtitle-hub.conf")
SH.self_path = function() return TMP .. "/sh-self2.lua" end
local o2 = io.open(TMP .. "/sh-self2.lua", "wb"); o2:write("old"); o2:close()
SH.run = function(c)
  if c:find("releases/latest", 1, true) then return '{"tag_name":"v9.9.9"}' end
  local out = c:match("%-o '([^']+)'")
  if out then local o = io.open(out, "wb"); o:write(good); o:close() end
  return ""
end
dialog_titles = {}
activate()
eq(dialog_titles[#dialog_titles], "SubtitleHub update", "update window shown first")
eq(find_label("New version: SubtitleHub V9.9.9") ~= nil, true, "update text")
local restarted = false
local real_restart = SH.restart_vlc
SH.restart_vlc = function() restarted = true; return true end
buttons["Update and restart VLC"]()
eq(restarted, true, "Update and restart VLC restarts after installing")
local fresh0 = io.open(TMP .. "/sh-self2.lua", "rb"); eq(fresh0:read("*a"), good, "restart button installed the file too"); fresh0:close()
SH.restart_vlc = real_restart
local o3 = io.open(TMP .. "/sh-self2.lua", "wb"); o3:write("old"); o3:close()
buttons["Update now"]()
eq(restarted, true, "Update now does not restart again")
local fresh = io.open(TMP .. "/sh-self2.lua", "rb"); eq(fresh:read("*a"), good, "update button installed the file"); fresh:close()
eq(#dialog_titles, 1, "no other window opened")
buttons["Later"]()
eq(dialog_titles[#dialog_titles], "SubtitleHub", "Later opens the main window")
os.remove(TMP .. "/sh-self2.lua"); os.remove(TMP .. "/sh-self2.lua.bak")
-- settings round trip, including keys with an underscore (source_os ...)
os.remove(TMP .. "/subtitle-hub.conf")
local rc = SH.load_conf()
rc.source_os, rc.source_yts, rc.lang2, rc.removetags = "no", "no", "en", "yes"
SH.save_conf(rc)
local rc2 = SH.load_conf()
eq(rc2.source_os, "no", "source_os survives save and load"); eq(rc2.source_yts, "no", "source_yts survives"); eq(rc2.source_gd, "yes", "source_gd keeps its value")
eq(rc2.lang2, "en", "lang2 survives"); eq(rc2.removetags, "yes", "removetags survives")
os.remove(TMP .. "/subtitle-hub.conf")

-- offline: one failed check, then no new check for an hour
os.remove(TMP .. "/subtitle-hub.conf")
local calls_n = 0
SH.run = function(c) if c:find("releases/latest", 1, true) then calls_n = calls_n + 1 end return "" end
activate()
eq(calls_n, 1, "first start checks"); eq(SH.load_conf().updfail ~= "0", true, "failure remembered")
activate()
eq(calls_n, 1, "second start within an hour does not check again")
local cf0 = io.open(TMP .. "/subtitle-hub.conf", "w"); cf0:write("updfail=" .. tostring(os.time() - 4000) .. "\n"); cf0:close()
activate()
eq(calls_n, 2, "an hour later it checks again")
-- no popup when the check is off or there is no newer version
os.remove(TMP .. "/subtitle-hub.conf")
local cf = io.open(TMP .. "/subtitle-hub.conf", "w"); cf:write("autoupdate=no\n"); cf:close()
dialog_titles = {}
activate()
eq(dialog_titles[#dialog_titles], "SubtitleHub", "update check off")
os.remove(TMP .. "/subtitle-hub.conf")
SH.run = function(c) if c:find("releases/latest", 1, true) then return '{"tag_name":"v0.0.1"}' end return "" end
dialog_titles = {}
activate()
eq(dialog_titles[#dialog_titles], "SubtitleHub", "no popup when up to date")
os.remove(TMP .. "/subtitle-hub.conf")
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
