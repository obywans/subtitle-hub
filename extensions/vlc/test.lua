-- Run: lua extensions/vlc/test.lua   (from the repository root)
-- Tests the pure helpers with a fake "vlc" table. Real VLC behavior needs a manual test (docs/vlc.md).
vlc = { config = { userdatadir = function() return os.getenv("TMPDIR") or "/tmp" end }, input = {}, dialog = function() end }
dofile("extensions/vlc/subtitle-hub.lua")

local fails = 0
local function eq(a, b, name)
  if a ~= b then fails = fails + 1; print("FAIL " .. name .. ": got [" .. tostring(a) .. "] expected [" .. tostring(b) .. "]") end
end

eq(SH.uri_to_path("file:///home/a%20b/c%C3%A9.mkv"), "/home/a b/c\195\169.mkv", "uri unix")
eq(SH.uri_to_path("file:///C:/Users/x/v.mkv"), "C:/Users/x/v.mkv", "uri windows")
eq(SH.uri_to_path("http://x/y"), nil, "uri http")
eq(SH.url_encode("The Show S01E02.mkv"), "The%20Show%20S01E02.mkv", "encode")
eq(SH.url_encode("a&b=c#d"), "a%26b%3Dc%23d", "encode reserved")
local d, f = SH.split_path("/a/b/c.mkv"); eq(d, "/a/b/", "dir"); eq(f, "c.mkv", "file")
d, f = SH.split_path("C:\\v\\c.mkv"); eq(d, "C:\\v\\", "dir win"); eq(f, "c.mkv", "file win")
eq(SH.strip_ext("Movie.2020.mkv"), "Movie.2020", "strip")
eq(SH.valid_site("https://user.github.io/subtitle-hub/"), true, "site ok")
eq(SH.valid_site("https://x.io/a b"), false, "site space")
eq(SH.valid_site("https://x.io/'; rm -rf ~"), false, "site quote")
eq(SH.valid_site("javascript:alert(1)"), false, "site scheme")
eq(SH.build_url("https://u.github.io/hub", { name = "A B.mkv", hash = "00ff", size = 12, lang = "es,en", to = "" }),
   "https://u.github.io/hub/#/vlc?name=A%20B.mkv&hash=00ff&size=12&lang=es%2Cen", "build_url")
eq(SH.parent_name("/Users/a/Movies/The Show/ep1.mkv"), "The Show", "parent")
eq(SH.parent_name("C:\\v\\Films\\a.mkv"), "Films", "parent win")
eq(SH.parent_name("a.mkv"), "", "parent none")
eq(SH.build_url("https://u/", { name = "a.mkv", dir = "Show 1" }), "https://u/#/vlc?name=a.mkv&dir=Show%201", "dir param")
eq(SH.open_command("https://x/#/a?b=c&d=e", "darwin"), "open 'https://x/#/a?b=c&d=e'", "open mac")
eq(SH.open_command("https://x/", "windows"), 'start "" "https://x/"', "open win")
eq(SH.open_command("https://x/", "linux"), "xdg-open 'https://x/' >/dev/null 2>&1 &", "open linux")
local l = SH.split_langs("es, EN;pt-br"); eq(#l, 3, "langs n"); eq(l[1], "es", "l1"); eq(l[3], "pt-br", "l3")
eq(SH.find_subtitle("/v/Movie.mkv", { "es", "en" }, function(p) return p == "/v/Movie.en.srt" or p == "/v/Movie.es.vtt" end), "/v/Movie.es.vtt", "find prefers first lang")
eq(SH.find_subtitle("/v/Movie.mkv", { "fr" }, function() return false end), nil, "find none")

eq(SH.clean_path('  "C:\\a b\\x.srt" '), "C:\\a b\\x.srt", "clean quotes")
eq(SH.is_subtitle_path("C:\\a\\x.SRT"), true, "ext srt")
eq(SH.is_subtitle_path("C:\\a\\Downloads"), false, "folder")
eq(SH.join("C:\\d\\", "a.srt"), "C:\\d\\a.srt", "join slash")
eq(SH.join("/d", "a.srt"), "/d/a.srt", "join none")
eq(SH.downloads_dir("windows", function(k) return k == "USERPROFILE" and "C:\\Users\\x" or nil end), "C:\\Users\\x\\Downloads", "dl win")
eq(SH.downloads_dir("darwin", function(k) return k == "HOME" and "/Users/x" or nil end), "/Users/x/Downloads", "dl mac")
eq(SH.find_subtitle("/v/Movie.mkv", { "es" }, function(p) return p == "/dl/Movie.es.srt" end, { "/v/", "/dl" }), "/dl/Movie.es.srt", "find in downloads")

eq(SH.folder_command("C:/v/a b/x.mkv", "windows"), 'explorer /select,"C:\\v\\a b\\x.mkv"', "folder win")
eq(SH.folder_command("/v/it's/x.mkv", "darwin"), "open -R '/v/it'\\''s/x.mkv'", "folder mac")
eq(SH.folder_command("/v/x.mkv", "linux"), "xdg-open '/v/' >/dev/null 2>&1 &", "folder linux")

-- Hash: file of 200000 bytes, byte i = (i*7+3) % 256. The expected value comes from an independent BigInt script in Node.
local tmp = (os.getenv("TMPDIR") or "/tmp") .. "/sh-hash-test.bin"
local out = assert(io.open(tmp, "wb"))
for i = 0, 199999 do out:write(string.char((i * 7 + 3) % 256)) end
out:close()
local h, size = SH.moviehash(tmp)
eq(h, "60a0df1f5fa2cd40", "moviehash")
eq(size, 200000, "size")
local small = (os.getenv("TMPDIR") or "/tmp") .. "/sh-small.bin"
out = assert(io.open(small, "wb")); out:write("abc"); out:close()
eq(SH.moviehash(small), nil, "small file")
eq(SH.moviehash("/nonexistent/file"), nil, "missing file")
os.remove(tmp); os.remove(small)

if fails > 0 then print(fails .. " test(s) failed"); os.exit(1) end
print("all Lua tests passed")
