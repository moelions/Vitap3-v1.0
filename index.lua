Sound.init()
math.randomseed(os.time())

-- Auto-create ux0:/music/ on first launch for new users
if not System.doesDirExist("ux0:/music") then
    System.createDirectory("ux0:/music")
end

-- Base Dark Colors
local bgDark       = Color.new(18, 18, 22)
local cardDark     = Color.new(32, 32, 38)
local barBg        = Color.new(45, 45, 55)
local white        = Color.new(255, 255, 255)
local gray         = Color.new(160, 160, 170)
local black        = Color.new(0, 0, 0)

-- PlayStation Accent Themes (with translucent silk ribbon layers)
local themes = {
    {
        name = "EMERALD GREEN",
        accent = Color.new(30, 215, 96),
        bright = Color.new(160, 255, 195),
        ribFill1 = Color.new(30, 215, 96, 48),
        ribFill2 = Color.new(90, 255, 145, 38),
        ribEdge  = Color.new(180, 255, 210, 190),
        rowHl  = Color.new(38, 52, 44)
    },
    {
        name = "PS2 BLUE",
        accent = Color.new(45, 135, 255),
        bright = Color.new(165, 215, 255),
        ribFill1 = Color.new(45, 135, 255, 52),
        ribFill2 = Color.new(115, 185, 255, 40),
        ribEdge  = Color.new(190, 225, 255, 190),
        rowHl  = Color.new(35, 44, 62)
    },
    {
        name = "PSP ORANGE",
        accent = Color.new(255, 130, 30),
        bright = Color.new(255, 210, 145),
        ribFill1 = Color.new(255, 130, 30, 52),
        ribFill2 = Color.new(255, 180, 95, 40),
        ribEdge  = Color.new(255, 225, 175, 190),
        rowHl  = Color.new(58, 44, 34)
    },
    {
        name = "CYBER PURPLE",
        accent = Color.new(185, 75, 255),
        bright = Color.new(235, 180, 255),
        ribFill1 = Color.new(185, 75, 255, 52),
        ribFill2 = Color.new(220, 140, 255, 40),
        ribEdge  = Color.new(240, 200, 255, 190),
        rowHl  = Color.new(48, 36, 62)
    }
}

local themeIdx = 1
local themeSavePath = "ux0:/data/vitap3_theme.txt"

if System.doesFileExist(themeSavePath) then
    local f = io.open(themeSavePath, "r")
    if f then
        local saved = tonumber(f:read("*a"))
        f:close()
        if saved and saved >= 1 and saved <= #themes then
            themeIdx = saved
        end
    end
end

local function saveTheme(idx)
    if not System.doesDirExist("ux0:/data") then
        System.createDirectory("ux0:/data")
    end
    local f = io.open(themeSavePath, "w")
    if f then
        f:write(tostring(idx))
        f:close()
    end
end

-- Helper: Format seconds into MM:SS
local function formatTime(sec)
    if sec < 0 then sec = 0 end
    local m = math.floor(sec / 60)
    local s = math.floor(sec % 60)
    return string.format("%02d:%02d", m, s)
end

-- Helper: Clean word-wrap so long lyric sentences wrap across lines without cutting words
local function wrapText(text, maxChars)
    if not text or #text == 0 then return {} end
    local lines = {}
    local currentLine = ""

    for word in string.gmatch(text, "%S+") do
        if #currentLine == 0 then
            if #word > maxChars then
                table.insert(lines, string.sub(word, 1, maxChars))
                currentLine = string.sub(word, maxChars + 1)
            else
                currentLine = word
            end
        elseif #currentLine + 1 + #word <= maxChars then
            currentLine = currentLine .. " " .. word
        else
            table.insert(lines, currentLine)
            currentLine = word
        end
    end

    if #currentLine > 0 then
        table.insert(lines, currentLine)
    end
    return lines
end

-- Helper: Parse .lrc synced lyrics file
local function loadLrcFile(lrcPath)
    if not System.doesFileExist(lrcPath) then return nil end
    local f = io.open(lrcPath, "r")
    if not f then return nil end

    local lines = {}
    for line in f:lines() do
        local min, sec, ms, text = string.match(line, "%[(%d+):(%d+)%.?(%d*)%](.*)")
        if min and sec then
            local frac = 0
            if ms and #ms > 0 then
                frac = tonumber(ms) / (10 ^ #ms)
            end
            local totalSec = tonumber(min) * 60 + tonumber(sec) + frac
            local cleanText = string.gsub(text or "", "^%s*(.-)%s*$", "%1")
            if #cleanText > 0 then
                table.insert(lines, { time = totalSec, text = cleanText })
            end
        end
    end
    f:close()

    if #lines == 0 then return nil end
    table.sort(lines, function(a, b) return a.time < b.time end)
    return lines
end

-- Helper: Check if file is supported audio
local function isAudioFile(filename)
    local lower = string.lower(filename)
    local ext = string.sub(lower, -4)
    return ext == ".wav" or ext == ".mp3" or ext == ".ogg"
end

-- Helper: Accurate Duration Detector
local mp3BitratesV1L3 = { 0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 0 }
local mp3BitratesV2L3 = { 0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 0 }

local function getTrackDuration(path, lrcPath)
    if not System.doesFileExist(path) then return 0 end
    local f = io.open(path, "rb")
    if not f then return 0 end

    local fileSize = f:seek("end")
    f:seek("set", 0)
    local head = f:read(8192) or ""
    f:close()

    local lower = string.lower(path)
    local ext = string.sub(lower, -4)

    if ext == ".wav" and #head >= 44 then
        local fmtPos = string.find(head, "fmt ", 1, true)
        local dataPos = string.find(head, "data", 1, true)
        if fmtPos and #head >= fmtPos + 19 then
            local b1, b2, b3, b4 = string.byte(head, fmtPos + 16, fmtPos + 19)
            local byteRate = b1 + b2 * 256 + b3 * 65536 + b4 * 16777216
            if byteRate > 0 then
                local dataSize = fileSize - 44
                if dataPos and #head >= dataPos + 7 then
                    local s1, s2, s3, s4 = string.byte(head, dataPos + 4, dataPos + 7)
                    local chunkSize = s1 + s2 * 256 + s3 * 65536 + s4 * 16777216
                    if chunkSize > 0 and chunkSize <= fileSize then
                        dataSize = chunkSize
                    end
                end
                return math.max(1, math.floor(dataSize / byteRate))
            end
        end
    end

    if ext == ".mp3" and fileSize > 0 then
        local startOffset = 1
        local audioBytes = fileSize
        if #head >= 10 and string.sub(head, 1, 3) == "ID3" then
            local b1, b2, b3, b4 = string.byte(head, 7, 10)
            local tagSize = (b1 * 2097152) + (b2 * 16384) + (b3 * 128) + b4
            if tagSize < fileSize then
                audioBytes = fileSize - tagSize
                startOffset = math.min(#head - 4, tagSize + 1)
            end
        end

        local detectedKbps = 320
        for pos = math.max(1, startOffset), #head - 3 do
            local b1, b2, b3 = string.byte(head, pos, pos + 2)
            if b1 == 0xFF and (b2 >= 0xE0) then
                local verBits = math.floor((b2 % 32) / 8)
                local layerBits = math.floor((b2 % 8) / 2)
                local brIdx = math.floor(b3 / 16) + 1
                if layerBits == 1 and brIdx >= 2 and brIdx <= 15 then
                    local kbps = (verBits == 3) and mp3BitratesV1L3[brIdx] or mp3BitratesV2L3[brIdx]
                    if kbps and kbps > 0 then
                        detectedKbps = kbps
                        break
                    end
                end
            end
        end

        local bytesPerSec = (detectedKbps * 1000) / 8
        return math.max(1, math.floor(audioBytes / bytesPerSec))
    end

    if ext == ".ogg" and fileSize > 0 then
        return math.max(1, math.floor(fileSize / 24000))
    end

    local lrc = loadLrcFile(lrcPath)
    if lrc and #lrc > 0 then
        return math.floor(lrc[#lrc].time + 5)
    end

    return 0
end

-- Helper: Scan a specific folder for songs
local function scanFolder(folderPath)
    local items = System.listDirectory(folderPath) or {}
    local tracks = {}
    for _, file in ipairs(items) do
        if not file.directory and isAudioFile(file.name) then
            local cleanTitle = string.sub(file.name, 1, -5)
            local fullPath = folderPath .. "/" .. file.name
            local lrcPath = folderPath .. "/" .. cleanTitle .. ".lrc"
            table.insert(tracks, {
                path = fullPath,
                title = cleanTitle,
                pngPath = folderPath .. "/" .. cleanTitle .. ".png",
                jpgPath = folderPath .. "/" .. cleanTitle .. ".jpg",
                lrcPath = lrcPath,
                duration = getTrackDuration(fullPath, lrcPath)
            })
        end
    end
    return tracks
end

-- Helper: Find cover image for a playlist
local function loadPlaylistThumb(folderPath, tracks)
    local candidates = {
        folderPath .. "/cover.jpg",
        folderPath .. "/cover.png"
    }
    for _, tr in ipairs(tracks) do
        table.insert(candidates, tr.jpgPath)
        table.insert(candidates, tr.pngPath)
    end
    for _, imgPath in ipairs(candidates) do
        if System.doesFileExist(imgPath) then
            return Graphics.loadImage(imgPath)
        end
    end
    return nil
end

-- Build Playlists
local playlists = {}
local allTracks = scanFolder("ux0:/music")
local rootItems = System.listDirectory("ux0:/music") or {}
local folderPlaylists = {}

for _, item in ipairs(rootItems) do
    if item.directory and item.name ~= "." and item.name ~= ".." then
        local subPath = "ux0:/music/" .. item.name
        local subTracks = scanFolder(subPath)
        if #subTracks > 0 then
            local thumb = loadPlaylistThumb(subPath, subTracks)
            table.insert(folderPlaylists, { name = item.name, tracks = subTracks, thumb = thumb })
            for _, t in ipairs(subTracks) do
                table.insert(allTracks, t)
            end
        end
    end
end

local allThumb = loadPlaylistThumb("ux0:/music", allTracks)
table.insert(playlists, { name = "ALL SONGS", tracks = allTracks, thumb = allThumb })
for _, fp in ipairs(folderPlaylists) do
    table.insert(playlists, fp)
end

-- Song list thumbnail cache
local songThumbCache = {}
local function clearSongThumbCache()
    for _, img in pairs(songThumbCache) do
        if img and img ~= false then
            Graphics.freeImage(img)
        end
    end
    songThumbCache = {}
end

local function getSongThumb(track)
    if songThumbCache[track.path] ~= nil then
        return songThumbCache[track.path] or nil
    end
    if System.doesFileExist(track.jpgPath) then
        songThumbCache[track.path] = Graphics.loadImage(track.jpgPath)
    elseif System.doesFileExist(track.pngPath) then
        songThumbCache[track.path] = Graphics.loadImage(track.pngPath)
    else
        songThumbCache[track.path] = false
    end
    return songThumbCache[track.path] or nil
end

-- Navigation & Playback State
local screenState = "PLAYLISTS"
local selectedPlaylistIdx = 1
local selectedSongIdx = 1
local scrollOffset = 0
local maxVisibleRows = 6

local activePlaylist = nil
local currentTrackIdx = 1
local song = nil
local coverImg = nil
local activeLyrics = nil
local isPlaying = false
local pocketLock = false
local fullVisualizer = false
local visStyle = 1
local visStyleNames = { "CLASSIC BARS", "MIRROR WAVE", "PSP RIBBON" }
local playMode = 1
local modeNames = { "LOOP ALL", "LOOP ONE", "SHUFFLE" }
local oldpad = 0

-- Timer & Beat-Synced PSP Visualizer State
local trackTimer = Timer.new()
local pausedTimeMs = 0
local NUM_BARS = 32
local eqBars = {}
local eqTargets = {}
local lastBeatIndex = -1
local ribbonEnergy = 0.35

for i = 1, NUM_BARS do
    eqBars[i] = 0.05
    eqTargets[i] = 0.05
end

local function getElapsedSec()
    if not song then return 0 end
    if isPlaying then
        return (pausedTimeMs + Timer.getTime(trackTimer)) / 1000
    else
        return pausedTimeMs / 1000
    end
end

local function getTopStatusText()
    local h, m = System.getTime()
    local bat = System.getBatteryPercentage()
    return string.format("%02d:%02d  |  %d%%", h, m, bat)
end

local function getCurrentLyricLines(lyrics, elapsed)
    if not lyrics or #lyrics == 0 then return nil, nil end
    local activeIdx = 0
    for i = 1, #lyrics do
        if elapsed >= lyrics[i].time then
            activeIdx = i
        else
            break
        end
    end
    if activeIdx == 0 then
        return "...", lyrics[1].text
    end
    local curr = lyrics[activeIdx].text
    local nextLine = (activeIdx < #lyrics) and lyrics[activeIdx + 1].text or ""
    return curr, nextLine
end

local function loadTrack(playlistObj, idx)
    if not playlistObj or #playlistObj.tracks == 0 then return end
    if song ~= nil then
        Sound.close(song)
        song = nil
    end
    if coverImg ~= nil then
        Graphics.freeImage(coverImg)
        coverImg = nil
    end
    activeLyrics = nil

    activePlaylist = playlistObj
    currentTrackIdx = idx
    local track = activePlaylist.tracks[currentTrackIdx]

    song = Sound.open(track.path)
    Sound.play(song, NO_LOOP)
    isPlaying = true
    pausedTimeMs = 0
    lastBeatIndex = -1
    Timer.reset(trackTimer)

    if System.doesFileExist(track.pngPath) then
        coverImg = Graphics.loadImage(track.pngPath)
    elseif System.doesFileExist(track.jpgPath) then
        coverImg = Graphics.loadImage(track.jpgPath)
    end

    activeLyrics = loadLrcFile(track.lrcPath)
end

local function nextTrack()
    if not activePlaylist or #activePlaylist.tracks == 0 then return end
    local total = #activePlaylist.tracks
    if playMode == 2 then
        loadTrack(activePlaylist, currentTrackIdx)
    elseif playMode == 3 and total > 1 then
        local nextIdx = currentTrackIdx
        while nextIdx == currentTrackIdx do
            nextIdx = math.random(1, total)
        end
        loadTrack(activePlaylist, nextIdx)
    else
        local nextIdx = currentTrackIdx + 1
        if nextIdx > total then nextIdx = 1 end
        loadTrack(activePlaylist, nextIdx)
    end
end

local function pressed(pad, btn)
    return Controls.check(pad, btn) and not Controls.check(oldpad, btn)
end

-- Helper: Draw a filled translucent PSP silk ribbon (100% fillRect, zero drawLine artifacts)
local function drawSilkRibbon(leftX, rightX, centerY, t, phaseA, phaseB, ampA, ampB, thickBase, fillCol, edgeCol)
    local slices = 180
    local span = rightX - leftX

    for s = 0, slices - 1 do
        local u = s / slices
        local x = math.floor(leftX + u * span)
        local nextX = math.floor(leftX + ((s + 1) / slices) * span)
        if nextX <= x then nextX = x + 1 end

        local env = math.sin(u * math.pi)
        env = env * env

        local yCenter = centerY
            + math.sin(u * math.pi * 1.65 + t * 0.85 + phaseA) * ampA * env * ribbonEnergy
            + math.cos(u * math.pi * 1.15 - t * 0.55 + phaseB) * ampB * env * ribbonEnergy

        local twist = 0.35 + 0.65 * math.abs(math.sin(u * math.pi * 1.4 + t * 0.6 + phaseA))
        local halfThick = math.max(2, math.floor(thickBase * twist * env * (0.55 + 0.55 * ribbonEnergy)))

        local yTop = math.floor(yCenter - halfThick)
        local yBot = math.floor(yCenter + halfThick)

        Graphics.fillRect(x, nextX, yTop, yBot, fillCol)
        Graphics.fillRect(x, nextX, yTop, yTop + 2, edgeCol)
        Graphics.fillRect(x, nextX, yBot - 2, yBot, edgeCol)
    end
end

while true do
    local pad = Controls.read()
    local curTheme = themes[themeIdx]
    local accent = curTheme.accent
    local accentBright = curTheme.bright
    local ribFill1 = curTheme.ribFill1
    local ribFill2 = curTheme.ribFill2
    local ribEdge  = curTheme.ribEdge
    local rowHighlight = curTheme.rowHl

    if song ~= nil and pressed(pad, SCE_CTRL_SQUARE) then
        pocketLock = not pocketLock
    end

    if isPlaying and song ~= nil and not Sound.isPlaying(song) then
        nextTrack()
    end

    local elapsed = getElapsedSec()
    if isPlaying then
        local beatFloat = elapsed * 1.96
        local beatIndex = math.floor(beatFloat)
        local beatPhase = beatFloat - beatIndex

        if beatIndex ~= lastBeatIndex then
            lastBeatIndex = beatIndex
            for i = 1, NUM_BARS do
                local normPos = (i - 1) / (NUM_BARS - 1)
                local arch = math.sin(normPos * math.pi)
                local wave = 0.5 + 0.5 * math.sin(beatIndex * 1.3 + i * 0.45)
                local randJitter = (math.random(75, 115) / 100)
                eqTargets[i] = math.min(1.0, (0.22 + 0.55 * arch * wave) * randJitter)
            end
        end

        local decay = 1.0 - (beatPhase * 0.35)
        local avgLevel = 0
        for i = 1, NUM_BARS do
            local goal = eqTargets[i] * decay
            eqBars[i] = eqBars[i] + (goal - eqBars[i]) * 0.14
            avgLevel = avgLevel + eqBars[i]
        end
        ribbonEnergy = ribbonEnergy + ((0.55 + (avgLevel / NUM_BARS) * 1.35) - ribbonEnergy) * 0.08
    else
        for i = 1, NUM_BARS do
            eqBars[i] = eqBars[i] + (0.04 - eqBars[i]) * 0.10
        end
        ribbonEnergy = ribbonEnergy + (0.25 - ribbonEnergy) * 0.06
    end

    if not pocketLock then
        if screenState == "PLAYLISTS" then
            if pressed(pad, SCE_CTRL_DOWN) and selectedPlaylistIdx < #playlists then
                selectedPlaylistIdx = selectedPlaylistIdx + 1
                if selectedPlaylistIdx - scrollOffset > maxVisibleRows then
                    scrollOffset = selectedPlaylistIdx - maxVisibleRows
                end
            elseif pressed(pad, SCE_CTRL_UP) and selectedPlaylistIdx > 1 then
                selectedPlaylistIdx = selectedPlaylistIdx - 1
                if selectedPlaylistIdx <= scrollOffset then
                    scrollOffset = selectedPlaylistIdx - 1
                end
            elseif pressed(pad, SCE_CTRL_TRIANGLE) then
                themeIdx = themeIdx + 1
                if themeIdx > #themes then themeIdx = 1 end
                saveTheme(themeIdx)
            elseif pressed(pad, SCE_CTRL_CROSS) then
                clearSongThumbCache()
                selectedSongIdx = 1
                scrollOffset = 0
                screenState = "SONGS"
            elseif pressed(pad, SCE_CTRL_SELECT) and song ~= nil then
                clearSongThumbCache()
                screenState = "PLAYER"
            end

        elseif screenState == "SONGS" then
            local currentList = playlists[selectedPlaylistIdx].tracks
            if pressed(pad, SCE_CTRL_DOWN) and selectedSongIdx < #currentList then
                selectedSongIdx = selectedSongIdx + 1
                if selectedSongIdx - scrollOffset > maxVisibleRows then
                    scrollOffset = selectedSongIdx - maxVisibleRows
                end
            elseif pressed(pad, SCE_CTRL_UP) and selectedSongIdx > 1 then
                selectedSongIdx = selectedSongIdx - 1
                if selectedSongIdx <= scrollOffset then
                    scrollOffset = selectedSongIdx - 1
                end
            elseif pressed(pad, SCE_CTRL_CROSS) and #currentList > 0 then
                clearSongThumbCache()
                loadTrack(playlists[selectedPlaylistIdx], selectedSongIdx)
                screenState = "PLAYER"
            elseif pressed(pad, SCE_CTRL_CIRCLE) then
                clearSongThumbCache()
                scrollOffset = 0
                screenState = "PLAYLISTS"
            elseif pressed(pad, SCE_CTRL_SELECT) and song ~= nil then
                clearSongThumbCache()
                screenState = "PLAYER"
            end

        elseif screenState == "PLAYER" then
            if pressed(pad, SCE_CTRL_UP) or pressed(pad, SCE_CTRL_DOWN) then
                fullVisualizer = not fullVisualizer
            elseif fullVisualizer and pressed(pad, SCE_CTRL_RIGHT) then
                visStyle = visStyle + 1
                if visStyle > 3 then visStyle = 1 end
            elseif fullVisualizer and pressed(pad, SCE_CTRL_LEFT) then
                visStyle = visStyle - 1
                if visStyle < 1 then visStyle = 3 end
            elseif pressed(pad, SCE_CTRL_CROSS) then
                if isPlaying then
                    pausedTimeMs = pausedTimeMs + Timer.getTime(trackTimer)
                    Sound.pause(song)
                    isPlaying = false
                else
                    Timer.reset(trackTimer)
                    Sound.resume(song)
                    isPlaying = true
                end
            elseif pressed(pad, SCE_CTRL_CIRCLE) then
                fullVisualizer = false
                scrollOffset = 0
                screenState = "SONGS"
            elseif pressed(pad, SCE_CTRL_TRIANGLE) then
                playMode = playMode + 1
                if playMode > 3 then playMode = 1 end
            elseif pressed(pad, SCE_CTRL_RTRIGGER) then
                if playMode == 2 then
                    local nextIdx = currentTrackIdx + 1
                    if nextIdx > #activePlaylist.tracks then nextIdx = 1 end
                    loadTrack(activePlaylist, nextIdx)
                else
                    nextTrack()
                end
            elseif pressed(pad, SCE_CTRL_LTRIGGER) then
                local prevIdx = currentTrackIdx - 1
                if prevIdx < 1 then prevIdx = #activePlaylist.tracks end
                loadTrack(activePlaylist, prevIdx)
            end
        end
    end

    Graphics.initBlend()

    if pocketLock then
        Screen.clear(black)
    else
        Screen.clear(bgDark)

        if not (screenState == "PLAYER" and fullVisualizer) then
            Graphics.fillRect(0, 960, 0, 55, cardDark)
            Graphics.debugPrint(30, 18, "VITAP3", accent)

            if song ~= nil and screenState ~= "PLAYER" then
                local activeTitle = activePlaylist.tracks[currentTrackIdx].title
                Graphics.debugPrint(145, 18, "PLAYING: " .. string.sub(activeTitle, 1, 28), accent)
                Graphics.debugPrint(615, 18, "SELECT: Player", white)
            end
            Graphics.debugPrint(800, 18, getTopStatusText(), gray)
        end

        if screenState == "PLAYLISTS" then
            Graphics.debugPrint(40, 75, "YOUR PLAYLISTS", white)
            Graphics.debugPrint(655, 75, "THEME: " .. curTheme.name, accent)

            for i = 1, maxVisibleRows do
                local idx = i + scrollOffset
                if idx <= #playlists then
                    local pl = playlists[idx]
                    local y = 110 + (i - 1) * 62
                    local isSel = (idx == selectedPlaylistIdx)

                    Graphics.fillRect(40, 920, y, y + 54, isSel and rowHighlight or cardDark)
                    if isSel then
                        Graphics.fillRect(40, 47, y, y + 54, accent)
                    end

                    Graphics.fillRect(56, 100, y + 5, y + 49, barBg)
                    if pl.thumb ~= nil then
                        local tw = Graphics.getImageWidth(pl.thumb)
                        local th = Graphics.getImageHeight(pl.thumb)
                        Graphics.drawScaleImage(56, y + 5, pl.thumb, 44 / tw, 44 / th)
                    else
                        Graphics.debugPrint(68, y + 18, "MP3", accent)
                    end

                    Graphics.debugPrint(118, y + 18, pl.name, isSel and accent or white)
                    Graphics.debugPrint(760, y + 18, #pl.tracks .. " tracks", gray)
                end
            end

            Graphics.debugPrint(40, 505, "D-PAD: Navigate   |   X: Open Playlist   |   TRIANGLE: Change Theme", gray)

        elseif screenState == "SONGS" then
            local pl = playlists[selectedPlaylistIdx]
            Graphics.debugPrint(40, 75, "PLAYLIST: " .. pl.name, accent)

            if #pl.tracks == 0 then
                Graphics.debugPrint(40, 140, "No audio files found. Add .mp3 / .wav / .ogg files to ux0:/music/", gray)
            else
                for i = 1, maxVisibleRows do
                    local idx = i + scrollOffset
                    if idx <= #pl.tracks then
                        local tr = pl.tracks[idx]
                        local y = 110 + (i - 1) * 62
                        local isSel = (idx == selectedSongIdx)
                        local thumb = getSongThumb(tr)

                        Graphics.fillRect(40, 920, y, y + 54, isSel and rowHighlight or cardDark)
                        if isSel then
                            Graphics.fillRect(40, 47, y, y + 54, accent)
                        end

                        Graphics.fillRect(56, 100, y + 5, y + 49, barBg)
                        if thumb ~= nil then
                            local tw = Graphics.getImageWidth(thumb)
                            local th = Graphics.getImageHeight(thumb)
                            Graphics.drawScaleImage(56, y + 5, thumb, 44 / tw, 44 / th)
                        else
                            Graphics.debugPrint(66, y + 18, string.format("%02d", idx), gray)
                        end

                        Graphics.debugPrint(118, y + 18, idx .. ". " .. tr.title, isSel and accent or white)
                    end
                end
            end

            Graphics.debugPrint(40, 505, "D-PAD: Scroll   |   X: Play Song   |   O: Back to Playlists", gray)

        elseif screenState == "PLAYER" and fullVisualizer then
            local track = activePlaylist.tracks[currentTrackIdx]
            local total = track.duration

            Graphics.fillRect(25, 470, 22, 130, cardDark)
            Graphics.fillRect(38, 122, 34, 118, barBg)
            if coverImg ~= nil then
                local w = Graphics.getImageWidth(coverImg)
                local h = Graphics.getImageHeight(coverImg)
                Graphics.drawScaleImage(38, 34, coverImg, 84 / w, 84 / h)
            else
                Graphics.debugPrint(55, 70, "VITAP3", accent)
            end

            Graphics.debugPrint(136, 36, string.sub(track.title, 1, 26), white)
            Graphics.debugPrint(136, 62, (isPlaying and "PLAYING" or "PAUSED") .. "  |  " .. modeNames[playMode], accent)

            local miniX1, miniX2 = 136, 450
            Graphics.fillRect(miniX1, miniX2, 92, 98, barBg)
            if total > 0 then
                local ratio = math.max(0.0, math.min(1.0, elapsed / total))
                local fillW = math.max(2, math.floor((miniX2 - miniX1) * ratio))
                Graphics.fillRect(miniX1, miniX1 + fillW, 92, 98, accent)
            else
                local pulseX = miniX1 + math.floor((elapsed * 45) % (miniX2 - miniX1 - 45))
                Graphics.fillRect(pulseX, pulseX + 45, 92, 98, accent)
            end
            Graphics.debugPrint(268, 105, formatTime(elapsed), white)

            Graphics.debugPrint(800, 25, getTopStatusText(), white)
            Graphics.debugPrint(630, 55, "STYLE: " .. visStyleNames[visStyle], accent)
            Graphics.debugPrint(630, 82, "LEFT/RIGHT: Change Style", gray)
            Graphics.debugPrint(630, 106, "UP/DOWN   : Normal View", gray)

            if activeLyrics ~= nil then
                local currLyric = getCurrentLyricLines(activeLyrics, elapsed)
                if currLyric then
                    local wrappedFull = wrapText(currLyric, 68)
                    for idx, wLine in ipairs(wrappedFull) do
                        if idx <= 2 then
                            Graphics.debugPrint(48, 148 + (idx - 1) * 20, wLine, accentBright)
                        end
                    end
                end
            end

            local startX = 48
            local barStep = 27
            local barWidth = 19

            if visStyle == 1 then
                local baseLineY = 485
                local maxBarHeight = 300
                Graphics.fillRect(40, 920, baseLineY + 2, baseLineY + 5, cardDark)
                for i = 1, NUM_BARS do
                    local bx = startX + (i - 1) * barStep
                    local bh = math.max(6, math.floor(eqBars[i] * maxBarHeight))
                    local col = (eqBars[i] > 0.65) and accentBright or accent
                    Graphics.fillRect(bx, bx + barWidth, baseLineY - bh, baseLineY, col)
                end

            elseif visStyle == 2 then
                local centerY = 340
                local maxHalfH = 160
                Graphics.fillRect(40, 920, centerY - 1, centerY + 1, cardDark)
                for i = 1, NUM_BARS do
                    local bx = startX + (i - 1) * barStep
                    local halfH = math.max(4, math.floor(eqBars[i] * maxHalfH))
                    local col = (eqBars[i] > 0.65) and accentBright or accent
                    Graphics.fillRect(bx, bx + barWidth, centerY - halfH, centerY + halfH, col)
                end

            elseif visStyle == 3 then
                local centerY = 345
                local leftX = 20
                local rightX = 940
                local t = elapsed * 1.4

                drawSilkRibbon(leftX, rightX, centerY, t, 0.0, 0.8, 72, 36, 48, ribFill1, ribEdge)
                drawSilkRibbon(leftX, rightX, centerY, t * 0.9, 2.1, 1.9, 64, 42, 42, ribFill2, ribEdge)
                drawSilkRibbon(leftX, rightX, centerY, t * 1.15, 4.2, 3.1, 55, 30, 34, ribFill1, accentBright)
            end

        elseif screenState == "PLAYER" then
            local track = activePlaylist.tracks[currentTrackIdx]
            local total = track.duration

            Graphics.fillRect(60, 320, 100, 360, cardDark)
            if coverImg ~= nil then
                local w = Graphics.getImageWidth(coverImg)
                local h = Graphics.getImageHeight(coverImg)
                Graphics.drawScaleImage(60, 100, coverImg, 260 / w, 260 / h)
            else
                Graphics.debugPrint(125, 220, "NO COVER", gray)
            end

            -- Word-Wrapped Full Lyrics Box under Cover Art (never cuts words!)
            if activeLyrics ~= nil then
                local currLyric, nextLyric = getCurrentLyricLines(activeLyrics, elapsed)
                Graphics.fillRect(60, 320, 372, 515, cardDark)
                Graphics.debugPrint(74, 380, "LYRICS", accent)

                local currLines = wrapText(currLyric or "", 23)
                local nextLines = wrapText(nextLyric or "", 23)
                local lineY = 406

                for _, line in ipairs(currLines) do
                    if lineY <= 492 then
                        Graphics.debugPrint(74, lineY, line, white)
                        lineY = lineY + 21
                    end
                end

                lineY = lineY + 4
                for _, line in ipairs(nextLines) do
                    if lineY <= 496 then
                        Graphics.debugPrint(74, lineY, line, gray)
                        lineY = lineY + 20
                    end
                end
            end

            Graphics.debugPrint(360, 100, activePlaylist.name .. " (" .. currentTrackIdx .. "/" .. #activePlaylist.tracks .. ")", accent)
            Graphics.debugPrint(360, 132, track.title, white)
            Graphics.debugPrint(360, 168, isPlaying and "Status: PLAYING" or "Status: PAUSED", isPlaying and accent or gray)

            Graphics.fillRect(360, 900, 205, 310, cardDark)

            local eqBaseY = 275
            for i = 1, 16 do
                local bx = 378 + (i - 1) * 11
                local bh = math.max(4, math.floor(eqBars[i * 2] * 52))
                local barCol = (eqBars[i * 2] > 0.65) and accentBright or accent
                Graphics.fillRect(bx, bx + 7, eqBaseY - bh, eqBaseY, barCol)
            end

            local barX1, barX2 = 570, 880
            local barY1, barY2 = 248, 258

            Graphics.fillRect(barX1, barX2, barY1, barY2, barBg)
            if total > 0 then
                local ratio = math.max(0.0, math.min(1.0, elapsed / total))
                local fillW = math.max(2, math.floor((barX2 - barX1) * ratio))
                Graphics.fillRect(barX1, barX1 + fillW, barY1, barY2, accent)
            else
                local pulseX = barX1 + math.floor((elapsed * 45) % (barX2 - barX1 - 60))
                Graphics.fillRect(pulseX, pulseX + 60, barY1, barY2, accent)
            end
            Graphics.debugPrint(700, 272, formatTime(elapsed), white)

            Graphics.fillRect(360, 900, 325, 495, cardDark)
            Graphics.debugPrint(380, 336, "X        : Play / Pause", white)
            Graphics.debugPrint(380, 360, "O        : Back to Playlist", white)
            Graphics.debugPrint(380, 384, "L / R    : Previous / Next Track", white)
            Graphics.debugPrint(380, 408, "UP/DOWN  : Full-Screen Visualizer", accent)
            Graphics.debugPrint(380, 432, "TRIANGLE : Mode (" .. modeNames[playMode] .. ")", white)
            Graphics.debugPrint(380, 456, "SQUARE   : Pocket Lock (Screen Off)", white)
        end
    end

    Graphics.termBlend()
    Screen.flip()

    oldpad = pad
end
