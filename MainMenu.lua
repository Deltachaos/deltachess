-- MainMenu.lua - Tabbed Play / History menu (Quick includes open lobbies)

local DeltaChess = LibStub("DeltaChess-1.0")
local DeltaChessFramework = LibStub("DeltachessFramework-1.0")

local COLOR = DeltaChessFramework.Constants.COLOR

local DEFAULT_RATING = DeltaChess.DEFAULT_RATING or 300
local TIME_OPTIONS = {
    { id = "1+0", label = "1+0", minutes = 1, increment = 0, bracket = "bullet", row = 1 },
    { id = "1+1", label = "1+1", minutes = 1, increment = 1, bracket = "bullet", row = 1 },
    { id = "2+1", label = "2+1", minutes = 2, increment = 1, bracket = "bullet", row = 1 },
    { id = "3+0", label = "3+0", minutes = 3, increment = 0, bracket = "blitz", row = 2 },
    { id = "3+2", label = "3+2", minutes = 3, increment = 2, bracket = "blitz", row = 2 },
    { id = "5+0", label = "5+0", minutes = 5, increment = 0, bracket = "blitz", row = 2 },
    { id = "5+3", label = "5+3", minutes = 5, increment = 3, bracket = "blitz", row = 2 },
    { id = "10+0", label = "10+0", minutes = 10, increment = 0, bracket = "rapid", row = 3 },
    { id = "10+5", label = "10+5", minutes = 10, increment = 5, bracket = "rapid", row = 3 },
    { id = "15+10", label = "15+10", minutes = 15, increment = 10, bracket = "rapid", row = 3 },
    { id = "unlimited", label = "Unlimited", unlimited = true, bracket = "unlimited", row = 4 },
    { id = "custom", label = "Custom time", custom = true, bracket = "rapid", row = 4 },
}

local function SetCheckLabel(check, text)
    local label = check.text or check.Text
    if label then
        label:SetText(text)
    end
end

local function highlightButton(btn, selected)
    if not btn then return end
    if selected then
        btn:Disable()
    else
        btn:Enable()
    end
end

-- Evenly space a row of buttons across a parent's width.
local function layoutFullWidthRow(anchorParent, buttons, opts)
    if not anchorParent or not buttons or #buttons == 0 then return end
    opts = opts or {}
    local gap = opts.gap or 4
    local height = opts.height or 24
    local widthParent = opts.widthParent or anchorParent
    local width = math.floor(widthParent:GetWidth() or 0)
    if width < 100 then width = opts.fallbackWidth or 560 end
    local count = #buttons
    local btnWidth = math.floor((width - gap * (count - 1)) / count)
    local point = opts.point or "TOPLEFT"
    local relativePoint = opts.relativePoint or point
    local x = opts.x or 0
    local y = opts.y or 0
    for i = 1, count do
        local btn = buttons[i]
        btn:SetSize(btnWidth, height)
        btn:ClearAllPoints()
        if i == 1 then
            btn:SetPoint(point, anchorParent, relativePoint, x, y)
        else
            btn:SetPoint("LEFT", buttons[i - 1], "RIGHT", gap, 0)
        end
    end
end

function DeltaChess:LayoutMainMenuNavButtons()
    local frame = self.frames and self.frames.mainMenu
    if not frame then return end
    if frame.profileBar and frame.tabPlay then
        layoutFullWidthRow(frame.profileBar, {
            frame.tabPlay,
            frame.tabPuzzle,
            frame.tabHistory,
            frame.tabAchievements,
            frame.tabAbout,
        }, {
            point = "TOPLEFT",
            relativePoint = "BOTTOMLEFT",
            x = 0,
            y = -8,
            gap = 4,
            height = 24,
            widthParent = frame.profileBar,
        })
    end
    if frame.playPanel and frame.playPanel.modeQuick then
        layoutFullWidthRow(frame.playPanel, {
            frame.playPanel.modeQuick,
            frame.playPanel.modeCustom,
            frame.playPanel.modeBot,
        }, {
            point = "TOPLEFT",
            relativePoint = "TOPLEFT",
            x = 0,
            y = 0,
            gap = 8,
            height = 28,
        })
    end
end

function DeltaChess:LayoutPlayActionButtons()
    local frame = self.frames and self.frames.mainMenu
    if not frame then return end
    if frame.quickArea and frame.quickArea.quickFindBtn then
        layoutFullWidthRow(frame.quickArea, { frame.quickArea.quickFindBtn }, {
            point = "BOTTOMLEFT",
            relativePoint = "BOTTOMLEFT",
            gap = 10,
            height = 45,
        })
    end
    if frame.customArea and frame.customArea.findMatchBtn and frame.customArea.challengeFriendBtn then
        layoutFullWidthRow(frame.customArea, {
            frame.customArea.findMatchBtn,
            frame.customArea.challengeFriendBtn,
        }, {
            point = "BOTTOMLEFT",
            relativePoint = "BOTTOMLEFT",
            gap = 10,
            height = 45,
        })
    end
    if frame.botArea and frame.botArea.playBotBtn then
        layoutFullWidthRow(frame.botArea, { frame.botArea.playBotBtn }, {
            point = "BOTTOMLEFT",
            relativePoint = "BOTTOMLEFT",
            gap = 10,
            height = 45,
        })
    end
end

function DeltaChess:EnsureRatings()
    if not self.db then return end
    self.db.ratings = self.db.ratings or {}
    for _, key in ipairs({ "bullet", "blitz", "rapid", "unlimited" }) do
        if type(self.db.ratings[key]) ~= "number" then
            self.db.ratings[key] = DEFAULT_RATING
        end
    end
end

function DeltaChess:GetRating(bracket)
    self:EnsureRatings()
    return self.db.ratings[bracket or "rapid"] or DEFAULT_RATING
end

function DeltaChess:ClockBracket(minutes, increment)
    if minutes == nil then return "unlimited" end
    local est = minutes + (increment or 0) * 2 / 3
    if est < 3 then return "bullet" end
    if est < 10 then return "blitz" end
    return "rapid"
end

function DeltaChess:BracketFromClock(clock)
    if type(clock) ~= "table" then return "unlimited" end
    local minutes = math.max(tonumber(clock.hostTime) or 0, tonumber(clock.opponentTime) or 0)
    local increment = math.max(tonumber(clock.hostInc) or 0, tonumber(clock.opponentInc) or 0)
    if minutes <= 0 and increment <= 0 then return "unlimited" end
    return self:ClockBracket(minutes, increment)
end

function DeltaChess:RememberNextGameBracket(bracket)
    self._nextGameBracket = bracket
end

function DeltaChess:ApplyEloForBracket(bracket)
    local chess = self:Chess()
    if not chess then return end
    chess:Elo(self:GetRating(bracket))
end

function DeltaChess:SetRating(bracket, value)
    self:EnsureRatings()
    local key = bracket or "rapid"
    self.db.ratings[key] = value
    self:ApplyEloForBracket(key)
    if self.UpdateProfileBar then
        self:UpdateProfileBar()
    end
end

-- M+/item-quality style Elo colors. Stops hold each band's color, then blend into the next.
-- Bands: gray <300, green 300-599, blue 600-899, purple 900-1199,
-- orange 1200-1499, pink 1500-1799, gold 1800+.
local ELO_COLOR_STOPS = {
    { 0,    0.616, 0.616, 0.616 }, -- gray
    { 200,  0.616, 0.616, 0.616 },
    { 300,  0.118, 1.000, 0.000 }, -- green
    { 500,  0.118, 1.000, 0.000 },
    { 600,  0.000, 0.439, 0.867 }, -- blue
    { 800,  0.000, 0.439, 0.867 },
    { 900,  0.639, 0.208, 0.933 }, -- purple
    { 1100, 0.639, 0.208, 0.933 },
    { 1200, 1.000, 0.502, 0.000 }, -- orange
    { 1400, 1.000, 0.502, 0.000 },
    { 1500, 1.000, 0.302, 1.000 }, -- pink
    { 1700, 1.000, 0.302, 1.000 },
    { 1800, 1.000, 0.820, 0.000 }, -- gold
    { 2200, 1.000, 0.820, 0.000 },
}

function DeltaChess:GetEloColorRGB(elo)
    elo = tonumber(elo)
    if not elo then
        return ELO_COLOR_STOPS[1][2], ELO_COLOR_STOPS[1][3], ELO_COLOR_STOPS[1][4]
    end
    if elo <= ELO_COLOR_STOPS[1][1] then
        return ELO_COLOR_STOPS[1][2], ELO_COLOR_STOPS[1][3], ELO_COLOR_STOPS[1][4]
    end
    local last = ELO_COLOR_STOPS[#ELO_COLOR_STOPS]
    if elo >= last[1] then
        return last[2], last[3], last[4]
    end
    for i = 1, #ELO_COLOR_STOPS - 1 do
        local a, b = ELO_COLOR_STOPS[i], ELO_COLOR_STOPS[i + 1]
        if elo >= a[1] and elo <= b[1] then
            local t = (b[1] > a[1]) and ((elo - a[1]) / (b[1] - a[1])) or 0
            return a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, a[4] + (b[4] - a[4]) * t
        end
    end
    return last[2], last[3], last[4]
end

function DeltaChess:GetEloColorCode(elo)
    local r, g, b = self:GetEloColorRGB(elo)
    return string.format("|cFF%02X%02X%02X",
        math.floor(r * 255 + 0.5),
        math.floor(g * 255 + 0.5),
        math.floor(b * 255 + 0.5))
end

function DeltaChess:FormatElo(elo)
    elo = tonumber(elo)
    if not elo then return "" end
    return string.format("%s%d|r", self:GetEloColorCode(elo), math.floor(elo + 0.5))
end

function DeltaChess:AppendElo(text, elo)
    local eloText = self:FormatElo(elo)
    if eloText == "" then return text or "" end
    return (text or "") .. " " .. eloText
end

function DeltaChess:GetBoardSideElo(board, side)
    if not board then return nil end
    if side == COLOR.WHITE then
        local elo = board:GetGameMeta("whiteElo")
        if type(elo) == "number" then return elo end
    elseif side == COLOR.BLACK then
        local elo = board:GetGameMeta("blackElo")
        if type(elo) == "number" then return elo end
    end
    if board.OneOpponentIsEngine and board:OneOpponentIsEngine() then
        local engineElo = board.GetEngineElo and board:GetEngineElo()
        local playerColor = board.GetPlayerColor and board:GetPlayerColor()
        if side ~= playerColor and type(engineElo) == "number" then
            return engineElo
        end
    end
    return nil
end

function DeltaChess:StoreBoardElos(board, whiteElo, blackElo, myColor)
    if not board then return end
    if type(whiteElo) == "number" then
        board:SetGameMeta("whiteElo", math.floor(whiteElo + 0.5))
    end
    if type(blackElo) == "number" then
        board:SetGameMeta("blackElo", math.floor(blackElo + 0.5))
    end
    if myColor == COLOR.WHITE then
        if type(whiteElo) == "number" then board:SetGameMeta("myElo", math.floor(whiteElo + 0.5)) end
        if type(blackElo) == "number" then board:SetGameMeta("opponentElo", math.floor(blackElo + 0.5)) end
    elseif myColor == COLOR.BLACK then
        if type(blackElo) == "number" then board:SetGameMeta("myElo", math.floor(blackElo + 0.5)) end
        if type(whiteElo) == "number" then board:SetGameMeta("opponentElo", math.floor(whiteElo + 0.5)) end
    end
end

function DeltaChess:ShouldRateNetworkGame(game, board)
    if not game then return false end
    if game._ratingApplied then return false end
    if board and board:GetGameMeta("_ratingApplied") then return false end
    if board and board.OneOpponentIsEngine and board:OneOpponentIsEngine() then return false end
    -- Explicit unranked only; otherwise rate wins, draws, flags, and resigns.
    if game.ranked == false then return false end
    if board and board:GetGameMeta("ranked") == false then return false end
    local clock = game.clock
    if clock and type(clock.hostTime) == "number" and type(clock.opponentTime) == "number" then
        if math.abs(clock.hostTime - clock.opponentTime) > 0.001 then
            return false -- handicap clocks stay unrated
        end
        if math.abs((clock.hostInc or 0) - (clock.opponentInc or 0)) > 0.001 then
            return false
        end
    end
    return true
end

-- Apply Elo for a finished network game. Result is from White ("1-0", "0-1", "1/2-1/2").
function DeltaChess:ApplyRatedGameResult(game, result)
    if not game then return end
    if result ~= "1-0" and result ~= "0-1" and result ~= "1/2-1/2" then return end
    local board = (self.NetworkBoard and self:NetworkBoard(game.id)) or DeltaChess.GetBoard(game.id)
    if not self:ShouldRateNetworkGame(game, board) then return end
    local chess = self:Chess()
    if not chess or not chess.EloAfter then return end

    local bracket = (board and board:GetGameMeta("bracket"))
        or self:BracketFromClock(game.clock)
        or "rapid"
    local myRating = (board and board:GetGameMeta("myElo")) or self:GetRating(bracket)
    local oppElo = board and board:GetGameMeta("opponentElo")
    if type(oppElo) ~= "number" and type(game.opponentElo) == "number" then
        oppElo = game.opponentElo
    end
    if type(oppElo) ~= "number" then
        local id = game.player and game.player.ChessId and game.player:ChessId()
        oppElo = id and id.elo
    end
    if type(oppElo) ~= "number" then
        oppElo = DEFAULT_RATING
    end
    if type(myRating) ~= "number" then
        myRating = self:GetRating(bracket)
    end

    local myColor = game.color
    local whiteRating = myColor == COLOR.WHITE and myRating or oppElo
    local blackRating = myColor == COLOR.BLACK and myRating or oppElo
    local whiteNew, blackNew, whiteDelta, blackDelta = chess:EloAfter(whiteRating, blackRating, result)
    if not whiteNew then return end

    local newRating = myColor == COLOR.WHITE and whiteNew or blackNew
    local delta = myColor == COLOR.WHITE and whiteDelta or blackDelta
    local oppNew = myColor == COLOR.WHITE and blackNew or whiteNew
    game._ratingApplied = true
    if board then
        board:SetGameMeta("_ratingApplied", true)
        board:SetGameMeta("myEloEnd", math.floor(newRating + 0.5))
        board:SetGameMeta("opponentEloEnd", math.floor(oppNew + 0.5))
        board:SetGameMeta("whiteEloEnd", math.floor(whiteNew + 0.5))
        board:SetGameMeta("blackEloEnd", math.floor(blackNew + 0.5))
    end

    local stored = math.floor(newRating + 0.5)
    local deltaRounded = math.floor(delta + (delta >= 0 and 0.5 or -0.5))
    self:SetRating(bracket, stored)
    local sign = deltaRounded >= 0 and "+" or ""
    self:Print(string.format(
        "Rating (%s): %s (%s%d)",
        bracket,
        self:FormatElo(stored),
        sign,
        deltaRounded
    ))
end

function DeltaChess:GetPlayTimeSelection()
    local frame = self.frames.mainMenu
    if not frame or not frame.playState then
        return { id = "10+5", minutes = 10, increment = 5, bracket = "rapid" }
    end
    local state = frame.playState
    if state.timeId == "custom" then
        local minutes = math.floor(frame.customArea.customTime.timeSlider:GetValue())
        local increment = math.floor(frame.customArea.customTime.incSlider:GetValue())
        return {
            id = "custom",
            minutes = minutes,
            increment = increment,
            bracket = self:ClockBracket(minutes, increment),
            custom = true,
        }
    end
    if state.timeId == "unlimited" then
        return { id = "unlimited", unlimited = true, bracket = "unlimited" }
    end
    for i = 1, #TIME_OPTIONS do
        if TIME_OPTIONS[i].id == state.timeId then
            return TIME_OPTIONS[i]
        end
    end
    return TIME_OPTIONS[9]
end

function DeltaChess:BuildPlayGameSettings(opponent, battleTag)
    local frame = self.frames.mainMenu
    local state = frame and frame.playState or {}
    local time = self:GetPlayTimeSelection()
    local ranked = state.ranked ~= false
    local color = ranked and "random" or (state.color or "random")
    local finalColor = color
    if finalColor == "random" then
        finalColor = math.random(2) == 1 and COLOR.WHITE or COLOR.BLACK
    end
    local handicapSeconds = 0
    local handicapSide = nil
    if not ranked and frame and frame.customArea.handicapSecondsSlider then
        handicapSeconds = math.floor(frame.customArea.handicapSecondsSlider:GetValue() or 0)
        if handicapSeconds > 0 then
            if state.handicapSide == "challenger" then
                handicapSide = finalColor
            elseif state.handicapSide == "opponent" then
                handicapSide = (finalColor == COLOR.WHITE) and COLOR.BLACK or COLOR.WHITE
            end
        end
    end
    return {
        opponent = opponent,
        opponentBattleTag = battleTag,
        challengerColor = finalColor,
        isRandom = color == "random",
        ranked = ranked,
        useClock = not time.unlimited,
        timeMinutes = time.minutes or 10,
        incrementSeconds = time.increment or 0,
        handicapSeconds = (handicapSeconds > 0) and handicapSeconds or nil,
        handicapSide = handicapSide,
        bracket = time.bracket,
    }
end

function DeltaChess:UpdateFindMatchButton()
    local frame = self.frames and self.frames.mainMenu
    if not frame then return end
    local searching = self.matchmaking and not self.matchmaking.state
    local label = searching and "Cancel search" or "Find match"
    if frame.customArea and frame.customArea.findMatchBtn then
        frame.customArea.findMatchBtn:SetText(label)
    end
    if frame.quickArea and frame.quickArea.quickFindBtn then
        frame.quickArea.quickFindBtn:SetText(searching and "Cancel search" or "Find match")
    end
end

function DeltaChess:UpdateOpenBoardButton()
    local frame = self.frames and self.frames.mainMenu
    local btn = frame and frame.profileBar and frame.profileBar.openBoardBtn
    if not btn then return end
    if self:GetMostRecentOpenableGameId() then
        btn:Enable()
    else
        btn:Disable()
    end
end

function DeltaChess:UpdateProfileBar()
    local frame = self.frames.mainMenu
    if not frame or not frame.profileBar then return end
    self:EnsureRatings()
    local _, preferred = self:GetLocalPlayerInfo()
    local r = self.db.ratings
    frame.profileBar.nameText:SetText(self:AppendElo(preferred or "Player", r.rapid))
    frame.profileBar.ratingsText:SetText(string.format(
        "Bullet %s  |  Blitz %s  |  Rapid %s  |  Unlimited %s",
        self:FormatElo(r.bullet),
        self:FormatElo(r.blitz),
        self:FormatElo(r.rapid),
        self:FormatElo(r.unlimited)
    ))
    if frame.profileBar.bg then
        frame.profileBar.bg:SetColorTexture(0.08, 0.1, 0.14, 0.9)
    end
    self:UpdateOpenBoardButton()
end

function DeltaChess:SelectMainMenuTab(tab)
    local frame = self.frames.mainMenu
    if not frame then return end
    frame.activeTab = tab
    local panels = {
        play = frame.playPanel,
        puzzle = frame.puzzlePanel,
        history = frame.historyPanel,
        achievements = frame.achievementsPanel,
        about = frame.aboutPanel,
    }
    for name, panel in pairs(panels) do
        if panel then
            if name == tab then panel:Show() else panel:Hide() end
        end
    end
    highlightButton(frame.tabPlay, tab == "play")
    highlightButton(frame.tabPuzzle, tab == "puzzle")
    highlightButton(frame.tabHistory, tab == "history")
    highlightButton(frame.tabAchievements, tab == "achievements")
    highlightButton(frame.tabAbout, tab == "about")
    if tab == "history" then
        self:RefreshMainMenuContent()
    elseif tab == "about" then
        self:RefreshAboutPanel()
    elseif tab == "play" then
        self:SelectPlayMode(frame.playState and frame.playState.mode or "quick")
    end
end

function DeltaChess:SelectPlayMode(mode)
    local frame = self.frames.mainMenu
    if not frame then return end
    frame.playState = frame.playState or {}
    frame.playState.mode = mode
    highlightButton(frame.playPanel.modeQuick, mode == "quick")
    highlightButton(frame.playPanel.modeCustom, mode == "custom")
    highlightButton(frame.playPanel.modeBot, mode == "bot")
    if frame.quickArea then
        if mode == "quick" then frame.quickArea:Show() else frame.quickArea:Hide() end
    end
    if frame.customArea then
        if mode == "custom" then frame.customArea:Show() else frame.customArea:Hide() end
    end
    if frame.botArea then
        if mode == "bot" then frame.botArea:Show() else frame.botArea:Hide() end
    end
    if mode == "custom" then
        self:UpdateCustomPlayVisibility()
    elseif mode == "bot" then
        self:EnsureBotControls()
    elseif mode == "quick" then
        self:RefreshLobbiesPanel()
    end
    self:LayoutPlayActionButtons()
end

function DeltaChess:SelectPlayTime(timeId)
    local frame = self.frames.mainMenu
    if not frame or not frame.playState then return end
    frame.playState.timeId = timeId
    if frame.timeButtons then
        for id, btn in pairs(frame.timeButtons) do
            highlightButton(btn, id == timeId)
        end
    end
    if frame.customArea and frame.customArea.customTime then
        if timeId == "custom" then
            frame.customArea.customTime:Show()
        else
            frame.customArea.customTime:Hide()
        end
    end
    self:UpdateCustomPlayVisibility()
end

function DeltaChess:UpdateCustomPlayVisibility()
    local frame = self.frames.mainMenu
    if not frame or not frame.customArea then return end
    local custom = frame.customArea
    local ranked = frame.playState.ranked ~= false
    local showUnranked = not ranked
    local showCustomTime = frame.playState.timeId == "custom"

    if showCustomTime then
        custom.customTime:Show()
    else
        custom.customTime:Hide()
    end
    custom.colorLabel:SetShown(showUnranked)
    custom.whiteBtn:SetShown(showUnranked)
    custom.blackBtn:SetShown(showUnranked)
    custom.randomBtn:SetShown(showUnranked)
    custom.handicapCheck:Hide()
    if custom.handicapLabel then
        custom.handicapLabel:SetShown(showUnranked)
    end
    custom.handicapSideDropdown:SetShown(showUnranked)
    custom.handicapSecondsSlider:SetShown(showUnranked)
    if custom.handicapSecondsValue then
        custom.handicapSecondsValue:SetShown(showUnranked)
    end

    -- Stack the controls under the time-button block so nothing overlaps.
    custom.customTime:ClearAllPoints()
    custom.customTime:SetPoint("TOPLEFT", custom.timeButtons, "BOTTOMLEFT", 0, -2)

    -- Gap under the time sliders (only used when Custom time is selected).
    -- This is relative to the slider widget itself — not customTime's frame bottom.
    local CUSTOM_TIME_RANKED_GAP = -14

    custom.rankedCheck:ClearAllPoints()
    if showCustomTime then
        custom.rankedCheck:SetPoint("TOPLEFT", custom.customTime.timeSlider, "BOTTOMLEFT", 0, CUSTOM_TIME_RANKED_GAP)
    else
        custom.rankedCheck:SetPoint("TOPLEFT", custom.timeButtons, "BOTTOMLEFT", 0, -8)
    end
    local anchor = custom.rankedCheck
    local y = -8

    if showUnranked then
        custom.colorLabel:ClearAllPoints()
        custom.colorLabel:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, y)
        custom.whiteBtn:ClearAllPoints()
        custom.whiteBtn:SetPoint("TOPLEFT", custom.colorLabel, "BOTTOMLEFT", 0, -6)
        custom.blackBtn:ClearAllPoints()
        custom.blackBtn:SetPoint("LEFT", custom.whiteBtn, "RIGHT", 6, 0)
        custom.randomBtn:ClearAllPoints()
        custom.randomBtn:SetPoint("LEFT", custom.blackBtn, "RIGHT", 6, 0)
        if custom.handicapLabel then
            custom.handicapLabel:ClearAllPoints()
            custom.handicapLabel:SetPoint("LEFT", custom.colorLabel, "RIGHT", 220, 0)
            custom.handicapSideDropdown:ClearAllPoints()
            custom.handicapSideDropdown:SetPoint("TOPLEFT", custom.handicapLabel, "BOTTOMLEFT", -15, -2)
        else
            custom.handicapSideDropdown:ClearAllPoints()
            custom.handicapSideDropdown:SetPoint("LEFT", custom.randomBtn, "RIGHT", 16, 0)
        end
        custom.handicapSecondsSlider:ClearAllPoints()
        custom.handicapSecondsSlider:SetPoint("TOPLEFT", custom.handicapSideDropdown, "BOTTOMLEFT", 15, -6)
        anchor = custom.whiteBtn
        y = -12
    end

    self:LayoutPlayActionButtons()

    local handicapActive = showUnranked and math.floor(custom.handicapSecondsSlider:GetValue() or 0) > 0
    if handicapActive then
        custom.findMatchBtn:Disable()
    else
        custom.findMatchBtn:Enable()
    end
    highlightButton(custom.whiteBtn, frame.playState.color == COLOR.WHITE)
    highlightButton(custom.blackBtn, frame.playState.color == COLOR.BLACK)
    highlightButton(custom.randomBtn, frame.playState.color == "random")
end

function DeltaChess:BuildTimeButtons(frame)
    if frame.timeButtons then return end
    frame.timeButtons = {}
    local parent = frame.customArea.timeButtons
    local rowX = { [1] = 0, [2] = 0, [3] = 0, [4] = 0 }
    for i = 1, #TIME_OPTIONS do
        local opt = TIME_OPTIONS[i]
        local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        btn:SetSize(opt.custom and 120 or 80, 26)
        local x = rowX[opt.row]
        local y = -((opt.row - 1) * 50)
        btn:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        btn:SetText(opt.label)
        btn:SetScript("OnClick", function()
            DeltaChess:SelectPlayTime(opt.id)
        end)
        frame.timeButtons[opt.id] = btn
        rowX[opt.row] = x + (opt.custom and 128 or 88)
    end
end

local function botEngineDisplayName(engineId)
    local engine = DeltaChessFramework.Engines:Get(engineId)
    if not engine then return "Select Engine" end
    local range = DeltaChessFramework.Engines:GetEloRange(engineId)
    if range then
        return engine.name .. " (" .. range[1] .. "-" .. range[2] .. ")"
    end
    return engine.name .. " (no ELO)"
end

local function botEngineDescription(engineId)
    local engine = DeltaChessFramework.Engines:Get(engineId)
    if not engine then return "" end
    local desc = engine.description or ""
    if engine.author then
        desc = desc .. " (by " .. engine.author
        if engine.portedBy then
            desc = desc .. ", Lua port: " .. engine.portedBy
        end
        desc = desc .. ")"
    elseif engine.portedBy then
        desc = desc .. " (Lua port: " .. engine.portedBy .. ")"
    end
    return desc
end

function DeltaChess:UpdateBotOpeningBooks(elo)
    local frame = self.frames.mainMenu
    if not frame or not frame.botArea then return end
    local bot = frame.botArea
    local OpeningBook = DeltaChessFramework.OpeningBook
    if not OpeningBook or not OpeningBook.IsAvailable() then
        bot.openingBookCheck:SetChecked(false)
        bot.openingBookCheck:Disable()
        bot.openingBookList:SetText("Opening book library not available")
        return
    end
    bot.openingBookCheck:Enable()
    local books = OpeningBook.GetBooksForElo(elo)
    if not books or #books == 0 then
        bot.openingBookList:SetText("No books for this ELO")
        return
    end
    local names = {}
    for i = 1, #books do
        names[i] = books[i].name or books[i].id
    end
    bot.openingBookList:SetText(table.concat(names, ", "))
end

function DeltaChess:EnsureBotControls()
    local frame = self.frames.mainMenu
    if not frame or not frame.botArea or frame.botReady then return end
    local bot = frame.botArea
    frame.botReady = true
    frame.playState.botColor = COLOR.WHITE
    frame.playState.botDifficulty = 1200
    frame.playState.botEngine = DeltaChessFramework.Engines:GetEffectiveDefaultId()

    local botWidth = math.floor(bot:GetWidth() or 560)
    if botWidth < 200 then botWidth = 560 end
    bot.diffSlider:SetWidth(botWidth)
    bot.diffDesc:SetWidth(botWidth)
    bot.diffDesc:SetJustifyH("LEFT")
    bot.diffDesc:SetWordWrap(true)
    bot.engineDescLabel:SetWidth(botWidth)
    bot.engineDescLabel:SetJustifyH("LEFT")
    bot.engineDescLabel:SetWordWrap(true)
    bot.engineDescLabel:SetTextColor(0.7, 0.7, 0.7)
    bot.openingBookList:SetWidth(math.max(100, botWidth - 24))
    bot.openingBookList:SetJustifyH("LEFT")
    bot.openingBookList:SetJustifyV("TOP")
    bot.openingBookList:SetWordWrap(true)
    bot.openingBookList:SetTextColor(0.6, 0.6, 0.6)

    SetCheckLabel(bot.openingBookCheck, "Use opening book")
    local OpeningBook = DeltaChessFramework.OpeningBook
    local booksAvailable = OpeningBook and OpeningBook.IsAvailable()
    bot.openingBookCheck:SetChecked(booksAvailable and true or false)
    if booksAvailable then
        bot.openingBookCheck:Enable()
    else
        bot.openingBookCheck:Disable()
    end

    local globalRange = DeltaChessFramework.Engines:GetGlobalEloRange()
    local slider = bot.diffSlider
    if globalRange then
        slider:SetMinMaxValues(globalRange[1], globalRange[2])
        slider:SetValue(math.max(globalRange[1], math.min(globalRange[2], 1200)))
        slider.Low:SetText(tostring(globalRange[1]))
        slider.High:SetText(tostring(globalRange[2]))
        slider:Enable()
        bot.diffValue:SetTextColor(1, 1, 1, 1)
        bot.diffLabel:SetTextColor(1, 0.82, 0, 1)
        bot.diffDesc:SetTextColor(0.5, 0.5, 0.5, 1)
    else
        slider:SetMinMaxValues(100, 2500)
        slider:SetValue(1200)
        slider:Disable()
        bot.diffValue:SetText("N/A")
        bot.diffValue:SetTextColor(0.5, 0.5, 0.5, 1)
        bot.diffLabel:SetTextColor(0.5, 0.5, 0.5, 1)
        bot.diffDesc:SetTextColor(0.4, 0.4, 0.4, 1)
        frame.playState.botDifficulty = nil
    end
    slider:SetValueStep(100)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    slider:SetScript("OnValueChanged", function(self, value)
        local gRange = DeltaChessFramework.Engines:GetGlobalEloRange()
        if not gRange then return end
        local elo = math.floor((value + 50) / 100) * 100
        elo = math.max(gRange[1], math.min(gRange[2], elo))
        frame.playState.botDifficulty = elo
        bot.diffValue:SetText(tostring(elo))
        DeltaChess:RefreshBotEngineDropdown()
        DeltaChess:UpdateBotOpeningBooks(elo)
    end)
    if frame.playState.botDifficulty then
        bot.diffValue:SetText(tostring(frame.playState.botDifficulty))
    end

    UIDropDownMenu_SetWidth(bot.engineDropdown, math.max(160, botWidth - 30))
    self:RefreshBotEngineDropdown()
    self:UpdateBotOpeningBooks(frame.playState.botDifficulty or 1200)

    local function updateColor()
        highlightButton(bot.whiteBtn, frame.playState.botColor == COLOR.WHITE)
        highlightButton(bot.blackBtn, frame.playState.botColor == COLOR.BLACK)
        highlightButton(bot.randomBtn, frame.playState.botColor == "random")
    end
    bot.whiteBtn:SetScript("OnClick", function()
        frame.playState.botColor = COLOR.WHITE
        updateColor()
    end)
    bot.blackBtn:SetScript("OnClick", function()
        frame.playState.botColor = COLOR.BLACK
        updateColor()
    end)
    bot.randomBtn:SetScript("OnClick", function()
        frame.playState.botColor = "random"
        updateColor()
    end)
    updateColor()

    bot.playBotBtn:SetScript("OnClick", function()
        local color = frame.playState.botColor
        if color == "random" then
            color = math.random(2) == 1 and COLOR.WHITE or COLOR.BLACK
        end
        frame:Hide()
        DeltaChess:StartComputerGame(color, frame.playState.botDifficulty, frame.playState.botEngine, {
            useClock = false,
            useOpeningBook = bot.openingBookCheck:GetChecked() and true or false,
        })
    end)
    self:LayoutPlayActionButtons()
end

function DeltaChess:RefreshBotEngineDropdown()
    local frame = self.frames.mainMenu
    if not frame or not frame.botArea then return end
    local bot = frame.botArea
    local elo = frame.playState.botDifficulty or 1200
    local engines = DeltaChessFramework.Engines:GetEnginesForElo(elo) or {}

    local bestEngine = nil
    for _, eng in ipairs(engines) do
        if eng.hasEloSupport then
            bestEngine = eng
            break
        end
    end
    if not bestEngine and #engines > 0 then
        bestEngine = engines[1]
    end
    if bestEngine then
        frame.playState.botEngine = bestEngine.id
    end

    UIDropDownMenu_Initialize(bot.engineDropdown, function(dropdown, level)
        local info = UIDropDownMenu_CreateInfo()
        local filtered = DeltaChessFramework.Engines:GetEnginesForElo(frame.playState.botDifficulty or 1200)
        for _, eng in ipairs(filtered) do
            local engineId = eng.id
            local displayName = botEngineDisplayName(engineId)
            info.text = displayName
            info.value = engineId
            info.checked = frame.playState.botEngine == engineId
            info.func = function()
                frame.playState.botEngine = engineId
                UIDropDownMenu_SetSelectedValue(dropdown, engineId)
                UIDropDownMenu_SetText(dropdown, displayName)
                bot.engineDescLabel:SetText(botEngineDescription(engineId))
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)

    if #engines == 0 then
        UIDropDownMenu_DisableDropDown(bot.engineDropdown)
        UIDropDownMenu_SetText(bot.engineDropdown, "No engine available")
        bot.engineDescLabel:SetText("")
        bot.engineLabel:SetTextColor(0.5, 0.5, 0.5, 1)
        bot.playBotBtn:Disable()
        return
    end

    UIDropDownMenu_EnableDropDown(bot.engineDropdown)
    bot.engineLabel:SetTextColor(1, 0.82, 0, 1)
    local selected = frame.playState.botEngine
    UIDropDownMenu_SetSelectedValue(bot.engineDropdown, selected)
    UIDropDownMenu_SetText(bot.engineDropdown, botEngineDisplayName(selected))
    bot.engineDescLabel:SetText(botEngineDescription(selected))
    bot.playBotBtn:Enable()
end

function DeltaChess:CountOpenLobbies()
    local chess = self.chess or (self.Chess and self:Chess())
    if not chess then return 0 end
    local list = chess:Lobbies() or {}
    local open = 0
    for i = 1, #list do
        local lobby = list[i]
        if not lobby:IsMine() then
            local cap = lobby:Capacity()
            local count = lobby:Count() or 0
            if type(cap) ~= "number" or cap <= 0 or count < cap then
                if not lobby:HasPassword() then
                    open = open + 1
                end
            end
        end
    end
    return open
end

function DeltaChess:RefreshLobbiesTabLabel()
    local frame = self.frames.mainMenu
    if not frame or not frame.playPanel or not frame.playPanel.modeQuick then return end
    frame.playPanel.modeQuick:SetText(string.format("Quick (%d)", self:CountOpenLobbies()))
end

function DeltaChess:RefreshLobbiesPanel()
    local frame = self.frames.mainMenu
    local quick = frame and frame.quickArea
    if not quick or not quick.lobbiesScroll then return end
    self:RefreshLobbiesTabLabel()
    local scrollChild = quick.scrollChild or ChessMainMenuLobbiesChild
    if quick.lobbiesScroll:GetScrollChild() ~= scrollChild then
        quick.lobbiesScroll:SetScrollChild(scrollChild)
    end
    local rowWidth = math.floor(quick.lobbiesScroll:GetWidth() or 0)
    if rowWidth < 100 then rowWidth = 545 end
    scrollChild:SetWidth(rowWidth)

    for _, child in ipairs({ scrollChild:GetChildren() }) do
        child:Hide()
        child:SetParent(nil)
    end
    for _, region in ipairs({ scrollChild:GetRegions() }) do
        region:Hide()
        region:SetParent(nil)
    end

    local chess = self:Chess()
    local list = chess and chess:Lobbies() or {}
    local y = 0
    if #list == 0 then
        local empty = scrollChild:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        empty:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, 0)
        empty:SetJustifyH("LEFT")
        empty:SetText("No open lobbies")
        empty:SetTextColor(0.5, 0.5, 0.5)
        scrollChild:SetHeight(40)
        return
    end
    for i = 1, #list do
        local lobby = list[i]
        local row = CreateFrame("Button", nil, scrollChild, "DeltaChessLobbyRowTemplate")
        row:SetWidth(rowWidth)
        row:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, -y)
        if i % 2 == 0 then
            row.bg:SetColorTexture(0.1, 0.1, 0.1, 0.5)
        else
            row.bg:SetColorTexture(0.15, 0.15, 0.15, 0.5)
        end
        local text = (lobby.ToString and lobby:ToString()) or lobby:Title() or lobby:Id()
        row.info:SetText(text)
        local cap = lobby:Capacity()
        local count = lobby:Count() or 0
        local full = type(cap) == "number" and cap > 0 and count >= cap
        local mine = lobby:IsMine()
        local locked = lobby:HasPassword()
        if mine or full or locked then
            row.joinBtn:Hide()
        else
            row.joinBtn:Show()
            row.joinBtn:SetScript("OnClick", function()
                DeltaChess:JoinLobbyFromMenu(lobby)
            end)
        end
        y = y + 40
    end
    scrollChild:SetHeight(math.max(y, 40))
end

function DeltaChess:JoinLobbyFromMenu(lobby)
    local chess = self:Chess()
    if not chess or not lobby then return end
    chess:Join(lobby, {
        onGame = function()
            if self.frames.mainMenu then self.frames.mainMenu:Hide() end
        end,
        onFail = function(_, message)
            self:Print("|cFFFF0000" .. tostring(message or "Could not join the lobby.") .. "|r")
        end,
    })
end

function DeltaChess:RefreshAboutPanel()
    local frame = self.frames.mainMenu
    if not frame or not frame.aboutPanel or frame.aboutReady then return end
    frame.aboutReady = true
    local about = frame.aboutPanel
    local PATREON_URL = "https://patreon.com/c/blingtronapp"
    local GITHUB_URL = "https://github.com/Deltachaos/deltachess"
    about.thankYou:SetWidth(610)
    about.desc:SetWidth(610)
    about.blingtron:SetWidth(610)
    about.enginesCredits:SetWidth(610)
    about.artworkLabel:SetWidth(610)
    about.licenseLabel:SetWidth(610)
    about.patreonEdit:SetText(PATREON_URL)
    about.patreonEdit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    about.patreonEdit:SetScript("OnEditFocusLost", function(self) self:SetText(PATREON_URL) end)
    about.patreonEdit:SetScript("OnChar", function(self) self:SetText(PATREON_URL) end)
    about.githubEdit:SetText(GITHUB_URL)
    about.githubEdit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    about.githubEdit:SetScript("OnEditFocusLost", function(self) self:SetText(GITHUB_URL) end)
    about.githubEdit:SetScript("OnChar", function(self) self:SetText(GITHUB_URL) end)
    local creditLines = {}
    for _, engine in pairs(DeltaChessFramework.Engines.Registry or {}) do
        local line = engine.name or engine.id
        if engine.author then line = line .. " by " .. engine.author end
        if engine.portedBy then line = line .. " (Lua port: " .. engine.portedBy .. ")" end
        if engine.license then line = line .. " - " .. engine.license end
        if engine.url then line = line .. "\n    " .. engine.url end
        table.insert(creditLines, line)
    end
    table.sort(creditLines)
    about.enginesCredits:SetText(table.concat(creditLines, "\n"))
end

function DeltaChess:ShowChallengeFriendDialog()
    if self.frames.challengeFriend and self.frames.challengeFriend:IsShown() then
        self.frames.challengeFriend:Hide()
        return
    end
    if not self.frames.challengeFriend then
        local frame = ChessChallengeFriendDialog
        frame:SetFrameStrata("DIALOG")
        frame:SetFrameLevel(200)
        self:MakeDraggable(frame)
        frame.TitleText:SetText("Challenge Friend")
        local scrollChild = frame.playerScroll.scrollChild or ChessChallengeFriendScrollChild
        if frame.playerScroll:GetScrollChild() ~= scrollChild then
            frame.playerScroll:SetScrollChild(scrollChild)
        end
        frame.scrollChild = scrollChild
        frame.cancelBtn:SetScript("OnClick", function() frame:Hide() end)
        frame.sendBtn:SetScript("OnClick", function()
            local input = frame.nameInput:GetText()
            if not input or input == "" then
                DeltaChess:Print("Please enter a player name!")
                return
            end
            DeltaChess:SendChallengeFromPlayTab(input)
            frame:Hide()
        end)
        self.frames.challengeFriend = frame
    end
    local frame = self.frames.challengeFriend
    frame.nameInput:SetText("")
    frame.statusText:SetText("Looking for players...")
    for _, child in ipairs({ frame.scrollChild:GetChildren() }) do
        child:Hide()
        child:SetParent(nil)
    end
    frame:Show()
    self:DiscoverPlayers("all", function(list)
        if not frame:IsShown() then return end
        frame.statusText:SetText(string.format("%d player(s) online", #list))
        local y = 0
        for i = 1, #list do
            local entry = list[i]
            local row = CreateFrame("Button", nil, frame.scrollChild, "DeltaChessPlayerRowTemplate")
            row:SetPoint("TOPLEFT", frame.scrollChild, "TOPLEFT", 0, -y)
            row:SetWidth(300)
            row.label:SetText(entry.fullName)
            row:SetScript("OnClick", function()
                DeltaChess:SendChallengeFromPlayTab(entry.fullName)
                frame:Hide()
            end)
            y = y + 26
        end
        frame.scrollChild:SetHeight(math.max(y, 40))
    end)
end

function DeltaChess:SendChallengeFromPlayTab(input)
    local target = input
    local battleTag = nil
    if input:find("#") then
        battleTag = input
    else
        target = self:NormalizePlayerName(input)
        local myCharName, myName = self:GetLocalPlayerInfo()
        if self:IsSamePlayer(target, myCharName) or self:IsSamePlayer(target, myName) then
            self:Print("You cannot challenge yourself!")
            return
        end
        battleTag = self.Bnet and self.Bnet.GetBattleTagForCharacter and self.Bnet:GetBattleTagForCharacter(target)
    end
    local settings = self:BuildPlayGameSettings(target, battleTag)
    self:SendChallenge(settings)
    if self.frames.mainMenu then self.frames.mainMenu:Hide() end
end

function DeltaChess:WireMainMenu()
    local frame = ChessMainMenu
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(100)
    self:MakeDraggable(frame)
    frame.TitleText:SetText("DeltaChess")
    frame.blingtronBg:SetColorTexture(0.1, 0.15, 0.2, 0.8)
    frame.blingtronText:SetWidth(630)

    frame.playState = {
        mode = "quick",
        timeId = "10+5",
        ranked = true,
        color = "random",
        handicapSide = "challenger",
    }
    frame.quickArea = frame.playPanel.quickArea
    frame.customArea = frame.playPanel.customArea
    frame.botArea = frame.playPanel.botArea

    self:BuildTimeButtons(frame)

    local historyScroll = frame.historyPanel.historyScroll
    local scrollChild = historyScroll.scrollChild or ChessMainMenuScrollChild
    if historyScroll:GetScrollChild() ~= scrollChild then
        historyScroll:SetScrollChild(scrollChild)
    end
    frame.scrollChild = scrollChild
    frame.historyScroll = historyScroll

    local lobbiesScroll = frame.quickArea.lobbiesScroll
    local lobbyChild = lobbiesScroll.scrollChild or ChessMainMenuLobbiesChild
    if lobbiesScroll:GetScrollChild() ~= lobbyChild then
        lobbiesScroll:SetScrollChild(lobbyChild)
    end
    frame.quickArea.scrollChild = lobbyChild

    frame.dndCheck = frame.profileBar.dndCheck
    SetCheckLabel(frame.dndCheck, "DND")
    frame.dndCheck:SetChecked(self.db.settings.dnd)
    frame.dndCheck:SetScript("OnClick", function(self)
        DeltaChess.db.settings.dnd = self:GetChecked()
        if DeltaChess.Minimap and DeltaChess.Minimap.UpdateDNDHighlight then
            DeltaChess.Minimap:UpdateDNDHighlight()
        end
    end)
    frame.dndCheck:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Do Not Disturb")
        GameTooltip:AddLine("When enabled, incoming challenge popups are blocked.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    frame.dndCheck:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    local openBoardBtn = frame.profileBar.openBoardBtn
    openBoardBtn:SetScript("OnClick", function()
        if DeltaChess:OpenMostRecentGame() then
            if DeltaChess.frames.mainMenu then
                DeltaChess.frames.mainMenu:Hide()
            end
        end
    end)
    openBoardBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Open Board")
        GameTooltip:AddLine("Open the most recent active or paused game.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    openBoardBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    self:UpdateOpenBoardButton()

    frame.tabPlay:SetScript("OnClick", function() DeltaChess:SelectMainMenuTab("play") end)
    frame.tabPuzzle:SetScript("OnClick", function() DeltaChess:SelectMainMenuTab("puzzle") end)
    frame.tabHistory:SetScript("OnClick", function() DeltaChess:SelectMainMenuTab("history") end)
    frame.tabAchievements:SetScript("OnClick", function() DeltaChess:SelectMainMenuTab("achievements") end)
    frame.tabAbout:SetScript("OnClick", function() DeltaChess:SelectMainMenuTab("about") end)

    local debugCheck = frame.aboutPanel.debugCheck
    SetCheckLabel(debugCheck, "Debug logging")
    debugCheck:SetChecked(self:MultiplayerDebugEnabled())
    debugCheck:SetScript("OnClick", function(self)
        DeltaChess:SetMultiplayerDebug(self:GetChecked())
    end)
    debugCheck:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Debug logging")
        GameTooltip:AddLine("Print multiplayer session traffic to chat.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    debugCheck:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    frame.playPanel.modeQuick:SetScript("OnClick", function() DeltaChess:SelectPlayMode("quick") end)
    frame.playPanel.modeCustom:SetScript("OnClick", function() DeltaChess:SelectPlayMode("custom") end)
    frame.playPanel.modeBot:SetScript("OnClick", function() DeltaChess:SelectPlayMode("bot") end)

    frame.quickArea.quickFindBtn:SetScript("OnClick", function()
        DeltaChess:FindMatch({ quick = true })
    end)

    local custom = frame.customArea
    SetCheckLabel(custom.rankedCheck, "Ranked")
    custom.rankedCheck:SetChecked(true)
    custom.rankedCheck:SetScript("OnClick", function(self)
        frame.playState.ranked = self:GetChecked() and true or false
        DeltaChess:UpdateCustomPlayVisibility()
    end)
    custom.whiteBtn:SetScript("OnClick", function()
        frame.playState.color = COLOR.WHITE
        DeltaChess:UpdateCustomPlayVisibility()
    end)
    custom.blackBtn:SetScript("OnClick", function()
        frame.playState.color = COLOR.BLACK
        DeltaChess:UpdateCustomPlayVisibility()
    end)
    custom.randomBtn:SetScript("OnClick", function()
        frame.playState.color = "random"
        DeltaChess:UpdateCustomPlayVisibility()
    end)

    custom.handicapCheck:Hide()
    UIDropDownMenu_SetWidth(custom.handicapSideDropdown, 160)
    UIDropDownMenu_Initialize(custom.handicapSideDropdown, function(dropdown, level)
        local choices = {
            { text = "Challenger", value = "challenger" },
            { text = "Opponent", value = "opponent" },
        }
        for i = 1, #choices do
            local info = UIDropDownMenu_CreateInfo()
            info.text = choices[i].text
            info.value = choices[i].value
            info.checked = frame.playState.handicapSide == choices[i].value
            info.func = function()
                frame.playState.handicapSide = choices[i].value
                UIDropDownMenu_SetText(dropdown, choices[i].text)
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)
    UIDropDownMenu_SetText(custom.handicapSideDropdown, "Challenger")
    custom.handicapSecondsSlider:SetMinMaxValues(0, 300)
    custom.handicapSecondsSlider:SetValue(0)
    custom.handicapSecondsSlider:SetValueStep(5)
    if custom.handicapSecondsSlider.SetObeyStepOnDrag then
        custom.handicapSecondsSlider:SetObeyStepOnDrag(true)
    end
    if custom.handicapSecondsSlider.Text then custom.handicapSecondsSlider.Text:SetText("") end
    if custom.handicapSecondsSlider.Low then custom.handicapSecondsSlider.Low:SetText("") end
    if custom.handicapSecondsSlider.High then custom.handicapSecondsSlider.High:SetText("") end
    if not custom.handicapSecondsValue then
        local valueText = custom:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        valueText:SetPoint("LEFT", custom.handicapSecondsSlider, "RIGHT", 12, 0)
        custom.handicapSecondsValue = valueText
    end
    local function updateHandicapSecondsValue(value)
        custom.handicapSecondsValue:SetText(math.floor(value or 0) .. "s")
    end
    updateHandicapSecondsValue(custom.handicapSecondsSlider:GetValue())
    custom.handicapSecondsSlider:SetScript("OnValueChanged", function(self, value)
        updateHandicapSecondsValue(value)
        DeltaChess:UpdateCustomPlayVisibility()
    end)

    local customTime = custom.customTime
    -- Values are shown beside the labels; hide OptionsSliderTemplate Low/High/Text
    -- so they don't stick past the frame and swallow Ranked spacing tweaks.
    local function stripSliderChrome(slider)
        if slider.Text then slider.Text:SetText("") end
        if slider.Low then slider.Low:SetText("") end
        if slider.High then slider.High:SetText("") end
    end
    customTime.timeSlider:SetMinMaxValues(1, 60)
    customTime.timeSlider:SetValue(10)
    customTime.timeSlider:SetValueStep(1)
    if customTime.timeSlider.SetObeyStepOnDrag then customTime.timeSlider:SetObeyStepOnDrag(true) end
    stripSliderChrome(customTime.timeSlider)
    customTime.timeSlider:SetScript("OnValueChanged", function(self, value)
        customTime.timeValue:SetText(tostring(math.floor(value)))
    end)
    customTime.incSlider:SetMinMaxValues(0, 60)
    customTime.incSlider:SetValue(0)
    customTime.incSlider:SetValueStep(1)
    if customTime.incSlider.SetObeyStepOnDrag then customTime.incSlider:SetObeyStepOnDrag(true) end
    stripSliderChrome(customTime.incSlider)
    customTime.incSlider:SetScript("OnValueChanged", function(self, value)
        customTime.incValue:SetText(tostring(math.floor(value)))
    end)

    custom.findMatchBtn:SetScript("OnClick", function()
        DeltaChess:FindMatch({ quick = false })
    end)
    custom.challengeFriendBtn:SetScript("OnClick", function()
        DeltaChess:ShowChallengeFriendDialog()
    end)

    self:SelectPlayTime("10+5")
    self.frames.mainMenu = frame

    local chess = self:Chess()
    if chess and chess.session and chess.session.OnLobbies then
        chess.session:OnLobbies(function()
            DeltaChess:RefreshLobbiesTabLabel()
            local menu = DeltaChess.frames.mainMenu
            if menu and menu.activeTab == "play" and menu.playState and menu.playState.mode == "quick" then
                DeltaChess:RefreshLobbiesPanel()
            end
        end)
    end
end

function DeltaChess:ShowMainMenu()
    if self.frames.mainMenu and self.frames.mainMenu:IsShown() then
        self.frames.mainMenu:Hide()
        return
    end
    if not self.frames.mainMenu then
        self:WireMainMenu()
    end
    self:EnsureRatings()
    self:UpdateProfileBar()
    self.frames.mainMenu.dndCheck:SetChecked(self.db.settings.dnd)
    if self.frames.mainMenu.aboutPanel and self.frames.mainMenu.aboutPanel.debugCheck then
        self.frames.mainMenu.aboutPanel.debugCheck:SetChecked(self:MultiplayerDebugEnabled())
    end
    self:UpdateOpenBoardButton()
    self:RefreshLobbiesTabLabel()
    self:UpdateFindMatchButton()
    self:SelectMainMenuTab(self.frames.mainMenu.activeTab or "play")
    self.frames.mainMenu:Show()
    self:LayoutMainMenuNavButtons()
    self:LayoutPlayActionButtons()
end
