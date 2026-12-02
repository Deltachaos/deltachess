-- UI.lua - DeltaChess board user interface
-- Window and widget layout is declared in Frames/Templates.xml and Frames/Windows.xml.
-- This file drives those widgets through the Widget API (SetScript, SetText, SetPoint, Show/Hide).

local DeltaChess = LibStub("DeltaChess-1.0")
local DeltaChessFramework = LibStub("DeltachessFramework-1.0")

DeltaChess.UI = {}

-- Piece textures indexed by UCI piece character (uppercase = white, lowercase = black)
DeltaChess.UI.PIECE_TEXTURES = {
    K = "Interface\\AddOns\\DeltaChess\\Textures\\white\\K",
    Q = "Interface\\AddOns\\DeltaChess\\Textures\\white\\Q",
    R = "Interface\\AddOns\\DeltaChess\\Textures\\white\\R",
    B = "Interface\\AddOns\\DeltaChess\\Textures\\white\\B",
    N = "Interface\\AddOns\\DeltaChess\\Textures\\white\\N",
    P = "Interface\\AddOns\\DeltaChess\\Textures\\white\\P",
    k = "Interface\\AddOns\\DeltaChess\\Textures\\black\\k",
    q = "Interface\\AddOns\\DeltaChess\\Textures\\black\\q",
    r = "Interface\\AddOns\\DeltaChess\\Textures\\black\\r",
    b = "Interface\\AddOns\\DeltaChess\\Textures\\black\\b",
    n = "Interface\\AddOns\\DeltaChess\\Textures\\black\\n",
    p = "Interface\\AddOns\\DeltaChess\\Textures\\black\\p",
}

-- Get texture path for a piece character
function DeltaChess.UI:GetPieceTexture(piece)
    return self.PIECE_TEXTURES[piece]
end

DeltaChess.UI.FILE_LABELS = {"a", "b", "c", "d", "e", "f", "g", "h"}

-- Local references for convenience
local PIECE_TEXTURES = DeltaChess.UI.PIECE_TEXTURES
local FILE_LABELS = DeltaChess.UI.FILE_LABELS
local Constants = DeltaChessFramework.Constants
local STATUS = {
    ACTIVE = Constants.STATUS_ACTIVE,
    PAUSED = Constants.STATUS_PAUSED,
    ENDED = Constants.STATUS_ENDED,
}
local COLOR = DeltaChessFramework.Constants.COLOR

--- Get a colored status text string for a board's current game state.
-- Returns a WoW color-coded string like "|cFFFF4444Checkmate — White wins|r"
-- @param board Board object
-- @param playerColor string|nil Optional player color (COLOR.WHITE or COLOR.BLACK) to show "YOUR TURN" / "Waiting..." for active games
-- @return string colored status text
function DeltaChess.UI:GetGameStatusText(board, playerColor)
    if board:IsPaused() then
        return "|cFFFFFF00Game Paused|r"
    elseif board:IsActive() then
        local turn = board:GetCurrentTurn()
        if playerColor then
            if turn == playerColor then
                return "|cFF00FF00YOUR TURN|r"
            else
                return "|cFF888888Waiting...|r"
            end
        end
        local turnColor = turn == COLOR.WHITE and "|cFFFFFFFF" or "|cFF888888"
        return turnColor .. (turn == COLOR.WHITE and "White" or "Black") .. " to move|r"
    end
    -- Game has ended
    local reason = board:GetEndReason()
    local result = board:GetResult()
    local winnerLabel = result == Constants.WHITE and "White" or (result == Constants.BLACK and "Black" or nil)
    
    -- Determine if player won or lost (if playerColor is provided)
    local playerWon = false
    if playerColor and result ~= Constants.DRAWN and result ~= Constants.TIMEOUT and result ~= Constants.ERROR then
        if (result == Constants.WHITE and playerColor == COLOR.WHITE) or
           (result == Constants.BLACK and playerColor == COLOR.BLACK) then
            playerWon = true
        end
    end
    
    -- Choose color: green for win, red for loss, yellow for draws
    local winColor = playerWon and "|cFF00FF00" or "|cFFFF4444"  -- Green if won, red if lost
    local drawColor = "|cFFFFFF00"  -- Yellow for draws
    
    if reason == Constants.REASON_CHECKMATE then
        return winColor .. "Checkmate - " .. (winnerLabel or "???") .. " wins|r"
    elseif reason == Constants.REASON_STALEMATE then
        return drawColor .. "Stalemate - Remis|r"
    elseif reason == Constants.REASON_FIFTY_MOVE then
        local drawDetail = " (50-move rule)"
        return drawColor .. "Remis" .. drawDetail .. "|r"
    elseif reason == Constants.REASON_THREEFOLD_REPETITION then
        return drawColor .. "Remis (threefold repetition)|r"
    elseif reason == Constants.REASON_FIVEFOLD_REPETITION then
        return drawColor .. "Remis (fivefold repetition)|r"
    elseif reason == Constants.REASON_REMIS then
        return drawColor .. "Remis by agreement|r"
    elseif reason == Constants.REASON_RESIGNATION then
        return winColor .. "Resignation - " .. (winnerLabel or "???") .. " wins|r"
    elseif reason == Constants.REASON_TIMEOUT then
        return winColor .. "Timeout - " .. (winnerLabel or "???") .. " wins|r"
    else
        return "|cFFFF4444Game Over|r"
    end
end

-- Square coordinate conversions
local FILE_TO_COL = { a = 1, b = 2, c = 3, d = 4, e = 5, f = 6, g = 7, h = 8 }

--- Parse a square string (e.g., "e2") into its components.
-- @param square string like "e2"
-- @return file string (e.g., "e"), rank number (e.g., 2), col number (1-8), row number (1-8)
-- @return nil, nil, nil, nil if invalid
local function ParseSquare(square)
    if not square or #square < 2 then
        return nil, nil, nil, nil
    end
    local file = square:sub(1, 1)
    local rank = tonumber(square:sub(2, 2))
    local col = FILE_TO_COL[file]
    if not col or not rank then
        return nil, nil, nil, nil
    end
    return file, rank, col, rank
end

-- Board layout constants (shared across functions)
local SQUARE_SIZE = 50
local BOARD_SIZE = SQUARE_SIZE * 8
local LABEL_SIZE = 20
local PLAYER_BAR_HEIGHT = 45
local RIGHT_PANEL_WIDTH = 220
local CAPTURED_PIECE_SIZE = 18

-- Animation settings
DeltaChess.UI.ANIMATION_DURATION = 0.2 -- seconds for piece movement animation
DeltaChess.UI.animatingPiece = nil -- currently animating piece frame

--------------------------------------------------------------------------------
-- CLOCK CALCULATION FUNCTIONS (delegate to Board:TimeLeft / Board:TimeThinking)
--------------------------------------------------------------------------------

-- Calculate remaining time for a player (uses board:TimeLeft when clock is enabled).
function DeltaChess.UI:CalculateRemainingTime(board, color)
    local settings = board:GetGameMeta("settings")
    if not settings or not settings.useClock then
        return nil
    end
    return board:TimeLeft(color)
end

-- Format time as MM:SS
function DeltaChess.UI:FormatTime(seconds)
    if not seconds then return "--:--" end
    seconds = math.floor(seconds)
    local mins = math.floor(seconds / 60)
    local secs = seconds % 60
    return string.format("%02d:%02d", mins, secs)
end

-- Calculate total thinking time for a color (uses board:TimeThinking).
function DeltaChess.UI:CalculateTotalThinkingTime(board, color)
    if not board then return 0 end
    return board:TimeThinking(color) or 0
end

--------------------------------------------------------------------------------
-- SHARED BOARD RENDERING FUNCTIONS
--------------------------------------------------------------------------------

-- Create board squares and labels on a container frame
-- Returns a table keyed by UCI square notation (e.g., squares.e4, squares.a1)
function DeltaChess.UI:CreateBoardSquares(container, squareSize, labelSize, flipBoard, interactive)
    local squares = {}
    local Board = DeltaChessFramework.Board
    
    -- Create rank labels (1-8 on left side)
    for i = 1, 8 do
        local rank = flipBoard and i or (9 - i)
        local label = container:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        label:SetPoint("RIGHT", container, "TOPLEFT", labelSize - 3, -labelSize/2 - (i - 1) * squareSize - squareSize/2)
        label:SetText(tostring(rank))
    end
    
    -- Create file labels (a-h on bottom)
    for i = 1, 8 do
        local file = flipBoard and FILE_LABELS[9 - i] or FILE_LABELS[i]
        local label = container:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        label:SetPoint("TOP", container, "BOTTOMLEFT", labelSize + (i - 1) * squareSize + squareSize/2, labelSize - 3)
        label:SetText(file)
    end
    
    -- Create squares keyed by UCI notation
    for row = 1, 8 do
        for col = 1, 8 do
            local uci = Board.ToSquare(row, col)
            local template = interactive and "DeltaChessSquareButtonTemplate" or "DeltaChessSquareFrameTemplate"
            local square = CreateFrame(interactive and "Button" or "Frame", nil, container, template)
            square:SetSize(squareSize, squareSize)

            -- Position based on board orientation
            local displayRow = flipBoard and row or (9 - row)
            local displayCol = flipBoard and (9 - col) or col

            square:SetPoint("TOPLEFT", container, "TOPLEFT",
                labelSize + (displayCol - 1) * squareSize, -(displayRow - 1) * squareSize)

            local isLightSquare = (row + col) % 2 ~= 0
            square.isLightSquare = isLightSquare
            if isLightSquare then
                square.bg:SetColorTexture(0.9, 0.9, 0.8, 1)
            else
                square.bg:SetColorTexture(0.6, 0.4, 0.2, 1)
            end

            square.checkIndicator:SetColorTexture(1, 0, 0, 0.5)
            square.checkIndicator:Hide()

            if interactive then
                square.highlight:SetColorTexture(0, 1, 0, 0.3)
                square.highlight:Hide()
                square.validMove:SetColorTexture(0, 1, 0, 0.6)
                square.validMove:Hide()
            end

            square.pieceTexture:SetSize(squareSize - 4, squareSize - 4)
            square.pieceTexture:Hide()
            
            square.uci = uci
            squares[uci] = square
        end
    end
    
    return squares
end

-- Recreate board squares with current frame.flipBoard (used when swapping sides).
-- Clears all children (labels + squares) from frame.boardContainer and creates new ones.
-- frame must have: boardContainer, flipBoard. After call, frame.squares is updated.
function DeltaChess.UI:RecreateBoardSquares(frame, interactive)
    local container = frame.boardContainer
    if not container then return end
    -- Remove all regions (rank/file labels are FontStrings, not returned by GetChildren)
    for _, region in ipairs({ container:GetRegions() }) do
        region:ClearAllPoints()
        region:SetParent(nil)
    end
    -- Remove all child frames (square frames)
    for _, child in ipairs({ container:GetChildren() }) do
        child:ClearAllPoints()
        child:SetParent(nil)
    end
    frame.squares = self:CreateBoardSquares(container, SQUARE_SIZE, LABEL_SIZE, frame.flipBoard, interactive)
end

-- Update piece display on squares from a board state (2D array or DeltaChessFramework.Board object)
-- lastMove can be a BoardMove object or have fromSquare/toSquare UCI strings
function DeltaChess.UI:RenderPieces(squares, boardState, lastMove)
    local Board = DeltaChessFramework.Board
    
    -- Get last move squares for highlighting
    local lastMoveFrom, lastMoveTo
    if lastMove then
        if lastMove.GetFromSquare then
            lastMoveFrom = lastMove:GetFromSquare()
            lastMoveTo = lastMove:GetToSquare()
        elseif lastMove.fromSquare then
            lastMoveFrom = lastMove.fromSquare
            lastMoveTo = lastMove.toSquare
        end
    end
    
    for row = 1, 8 do
        for col = 1, 8 do
            local uci = Board.ToSquare(row, col)
            local square = squares[uci]
            local piece
            
            -- Support both raw 2D arrays and DeltaChessFramework.Board objects
            if boardState.GetPiece then
                piece = boardState:GetPiece(row, col)
            elseif boardState[row] then
                piece = boardState[row][col]
            end
            
            -- Hide all highlights first
            if square.checkIndicator then square.checkIndicator:Hide() end
            if square.highlight then square.highlight:Hide() end
            if square.validMove then square.validMove:Hide() end
            
            -- Last move: highlight via background color (always visible, not covered by pieces)
            local isLastMoveSquare = (uci == lastMoveFrom or uci == lastMoveTo)
            if isLastMoveSquare then
                -- Subtle yellow highlight, respecting light/dark squares
                if square.isLightSquare then
                    square.bg:SetColorTexture(0.96, 0.94, 0.72, 1)
                else
                    square.bg:SetColorTexture(0.72, 0.6, 0.28, 1)
                end
            else
                if square.isLightSquare then
                    square.bg:SetColorTexture(0.9, 0.9, 0.8, 1)
                else
                    square.bg:SetColorTexture(0.6, 0.4, 0.2, 1)
                end
            end
            
            -- Show check indicator on king's square when board is in check (game and replay)
            if square.checkIndicator and boardState.InCheck and boardState.GetCurrentTurn and boardState:InCheck() then
                local currentTurn = boardState:GetCurrentTurn()
                local kingPiece = (currentTurn == COLOR.WHITE) and "K" or "k"
                if piece == kingPiece then
                    square.checkIndicator:Show()
                end
            end
            
            -- Update piece texture
            if piece then
                local texturePath = DeltaChess.UI:GetPieceTexture(piece)
                if texturePath then
                    square.pieceTexture:SetTexture(texturePath)
                    square.pieceTexture:Show()
                else
                    square.pieceTexture:Hide()
                end
            else
                square.pieceTexture:Hide()
            end
        end
    end
end

-- Get initial chess board state as 2D array
function DeltaChess.UI:GetInitialBoardState()
    local board = {}
    for row = 1, 8 do
        board[row] = {}
        for col = 1, 8 do
            board[row][col] = nil
        end
    end
    -- Use piece characters: R, N, B, Q, K for white; r, n, b, q, k for black
    local whiteBackRow = {"R", "N", "B", "Q", "K", "B", "N", "R"}
    local blackBackRow = {"r", "n", "b", "q", "k", "b", "n", "r"}
    for col = 1, 8 do
        -- Row 1 = white back rank, Row 2 = white pawns
        -- Row 7 = black pawns, Row 8 = black back rank
        board[1][col] = whiteBackRow[col]
        board[2][col] = "P"
        board[7][col] = "p"
        board[8][col] = blackBackRow[col]
    end
    return board
end

-- Apply moves to a board state (for replay)
function DeltaChess.UI:ApplyMovesToBoard(board, moves, upToIndex)
    for i = 1, upToIndex do
        local move = moves[i]
        if move then
            local _, fromRow, fromCol = ParseSquare(move:GetFromSquare())
            local _, toRow, toCol = ParseSquare(move:GetToSquare())
            local castle = move:GetCastle()
            local promotion = move:GetPromotion()
            local enPassant = move:IsEnPassant()
            
            if castle and fromRow then
                local row = fromRow
                if move:IsKingsideCastle() then
                    board[row][7] = board[row][5]
                    board[row][6] = board[row][8]
                    board[row][5] = nil
                    board[row][8] = nil
                elseif move:IsQueensideCastle() then
                    board[row][3] = board[row][5]
                    board[row][4] = board[row][1]
                    board[row][5] = nil
                    board[row][1] = nil
                end
            elseif fromRow and fromCol and toRow and toCol then
                local piece = board[fromRow][fromCol]
                if piece then
                    if promotion then
                        -- Convert promotion char to correct case based on piece color
                        local isWhite = DeltaChessFramework.Board.IsPieceColor(piece, COLOR.WHITE)
                        piece = isWhite and promotion:upper() or promotion:lower()
                    end
                    board[toRow][toCol] = piece
                    board[fromRow][fromCol] = nil
                    
                    if enPassant then
                        board[fromRow][toCol] = nil
                    end
                end
            end
        end
    end
    return board
end

--------------------------------------------------------------------------------
-- PIECE MOVEMENT ANIMATION
--------------------------------------------------------------------------------

-- Animate a piece moving from one square to another
-- frame: the chess board frame
-- fromUci, toUci: UCI square notation (e.g., "e2", "e4")
-- piece: the piece character (e.g., "P", "n")
-- onComplete: optional callback when animation finishes
function DeltaChess.UI:AnimatePieceMove(frame, fromUci, toUci, piece, onComplete)
    if not frame or not frame.squares then
        if onComplete then onComplete() end
        return
    end
    
    local fromSquare = frame.squares[fromUci]
    local toSquare = frame.squares[toUci]
    
    if not fromSquare or not toSquare then
        if onComplete then onComplete() end
        return
    end
    
    -- Get the texture path for the piece
    local texturePath = DeltaChess.UI:GetPieceTexture(piece)
    if not texturePath then
        if onComplete then onComplete() end
        return
    end
    
    -- Create or reuse the floating animation frame
    if not self.animatingPiece then
        local animFrame = DeltaChessAnimatingPiece
        animFrame:SetFrameStrata("TOOLTIP")
        animFrame:SetSize(SQUARE_SIZE - 4, SQUARE_SIZE - 4)
        self.animatingPiece = animFrame
    end
    
    local animFrame = self.animatingPiece
    
    -- Stop any existing animation and hide immediately
    if animFrame.animGroup then
        animFrame.animGroup:Stop()
    end
    animFrame:Hide()
    
    -- Set up the piece texture
    animFrame.texture:SetTexture(texturePath)
    
    -- Apply the same scale as the board frame (for minimized mode)
    local frameScale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    animFrame:SetScale(frameScale)
    animFrame:SetSize(SQUARE_SIZE - 4, SQUARE_SIZE - 4)
    
    -- Calculate positions (get center of each square)
    local fromX, fromY = fromSquare:GetCenter()
    local toX, toY = toSquare:GetCenter()
    
    if not fromX or not toX then
        if onComplete then onComplete() end
        return
    end
    
    -- Position at source (adjust for scale)
    animFrame:ClearAllPoints()
    animFrame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", fromX, fromY)
    animFrame:Show()
    
    -- Hide the piece at destination during animation (it will be shown by UpdateBoard after)
    -- Note: source piece is already gone from board state, so no need to hide it
    
    -- Create animation group
    if not animFrame.animGroup then
        animFrame.animGroup = animFrame:CreateAnimationGroup()
        
        local move = animFrame.animGroup:CreateAnimation("Translation")
        move:SetOrder(1)
        move:SetSmoothing("IN_OUT")
        animFrame.moveAnim = move
    end
    
    -- Calculate offset from current position to target
    local offsetX = toX - fromX
    local offsetY = toY - fromY
    
    -- Configure animation
    animFrame.moveAnim:SetOffset(offsetX, offsetY)
    animFrame.moveAnim:SetDuration(self.ANIMATION_DURATION)
    
    -- Store callback and destination info
    animFrame.onComplete = onComplete
    animFrame.destSquare = toSquare
    
    -- Set up completion handler
    animFrame.animGroup:SetScript("OnFinished", function()
        animFrame:Hide()
        if animFrame.onComplete then
            animFrame.onComplete()
        end
    end)
    
    -- Start animation
    animFrame.animGroup:Play()
end

-- Animate a piece move on a replay board (or any board using RenderPieces)
-- Uses BoardMove methods for UCI squares
function DeltaChess.UI:AnimateReplayMove(frame, move, onComplete)
    if not frame or not frame.squares or not move then
        if onComplete then onComplete() end
        return
    end
    
    -- Restore any pieces that were hidden by a previous interrupted animation
    if frame._hiddenPieces then
        for _, info in ipairs(frame._hiddenPieces) do
            if info.texture then
                info.texture:SetAlpha(1)
            end
        end
    end
    frame._hiddenPieces = {} -- Reset for this animation
    
    -- Extract move squares using BoardMove methods
    local fromSquare = move:GetFromSquare()
    local toSquare = move:GetToSquare()
    local castle = move:GetCastle()
    local pieceChar = move:GetPiece() or "P"
    local promotion = move:GetPromotion()
    
    if not fromSquare or fromSquare == "" or not toSquare or toSquare == "" then
        if onComplete then onComplete() end
        return
    end
    
    -- For promotion, use the promoted piece (with correct case for color)
    if promotion then
        local isWhite = DeltaChessFramework.Board.IsPieceColor(pieceChar, COLOR.WHITE)
        pieceChar = isWhite and promotion:upper() or promotion:lower()
    end
    local destSquare = frame.squares[toSquare]
    
    -- Hide destination piece during animation using alpha (prevents flicker)
    if destSquare and destSquare.pieceTexture then
        destSquare.pieceTexture:SetAlpha(0)
        table.insert(frame._hiddenPieces, {texture = destSquare.pieceTexture})
    end
    
    if castle then
        -- Castling animation - determine rook squares based on piece color
        local isWhite = DeltaChessFramework.Board.IsPieceColor(pieceChar, COLOR.WHITE)
        local rookFromSquare, rookToSquare
        if move:IsKingsideCastle() then
            rookFromSquare = isWhite and "h1" or "h8"
            rookToSquare = isWhite and "f1" or "f8"
        else
            rookFromSquare = isWhite and "a1" or "a8"
            rookToSquare = isWhite and "d1" or "d8"
        end
        
        -- Rook character: R for white, r for black
        local rookChar = isWhite and "R" or "r"
        local rookDestSquareFrame = frame.squares[rookToSquare]
        
        if rookDestSquareFrame and rookDestSquareFrame.pieceTexture then
            rookDestSquareFrame.pieceTexture:SetAlpha(0)
            table.insert(frame._hiddenPieces, {texture = rookDestSquareFrame.pieceTexture})
        end
        
        self:AnimateCastling(frame, fromSquare, toSquare,
            rookFromSquare, rookToSquare,
            pieceChar, rookChar,
            function()
                -- Restore alpha after animation (also clears tracking)
                if destSquare and destSquare.pieceTexture then
                    destSquare.pieceTexture:SetAlpha(1)
                end
                if rookDestSquareFrame and rookDestSquareFrame.pieceTexture then
                    rookDestSquareFrame.pieceTexture:SetAlpha(1)
                end
                frame._hiddenPieces = nil
                if onComplete then onComplete() end
            end)
    else
        -- Regular move animation
        self:AnimatePieceMove(frame, fromSquare, toSquare, pieceChar,
            function()
                -- Restore alpha after animation (also clears tracking)
                if destSquare and destSquare.pieceTexture then
                    destSquare.pieceTexture:SetAlpha(1)
                end
                frame._hiddenPieces = nil
                if onComplete then onComplete() end
            end)
    end
end

-- Animate a castling move (king + rook)
-- Uses UCI square notation
function DeltaChess.UI:AnimateCastling(frame, kingFromSquare, kingToSquare, rookFromSquare, rookToSquare, kingPiece, rookPiece, onComplete)
    -- Animate both pieces simultaneously
    local completed = 0
    local totalPieces = 2
    
    local function checkComplete()
        completed = completed + 1
        if completed >= totalPieces and onComplete then
            onComplete()
        end
    end
    
    -- Create a second animation frame for the rook
    if not self.animatingPiece2 then
        local animFrame = DeltaChessAnimatingPiece2
        animFrame:SetFrameStrata("TOOLTIP")
        animFrame:SetSize(SQUARE_SIZE - 4, SQUARE_SIZE - 4)
        self.animatingPiece2 = animFrame
    end
    
    -- Animate king using primary animation frame
    self:AnimatePieceMove(frame, kingFromSquare, kingToSquare, kingPiece, checkComplete)
    
    -- Animate rook using secondary frame
    local rookFrame = self.animatingPiece2
    local fromSquare = frame.squares[rookFromSquare]
    local toSquare = frame.squares[rookToSquare]
    
    if fromSquare and toSquare then
        local texturePath = DeltaChess.UI:GetPieceTexture(rookPiece)
        if texturePath then
            if rookFrame.animGroup then
                rookFrame.animGroup:Stop()
            end
            rookFrame:Hide()
            
            rookFrame.texture:SetTexture(texturePath)
            
            -- Apply the same scale as the board frame (for minimized mode)
            local frameScale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
            rookFrame:SetScale(frameScale)
            rookFrame:SetSize(SQUARE_SIZE - 4, SQUARE_SIZE - 4)
            
            local fromX, fromY = fromSquare:GetCenter()
            local toX, toY = toSquare:GetCenter()
            
            if fromX and toX then
                rookFrame:ClearAllPoints()
                rookFrame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", fromX, fromY)
                rookFrame:Show()
                
                if not rookFrame.animGroup then
                    rookFrame.animGroup = rookFrame:CreateAnimationGroup()
                    local move = rookFrame.animGroup:CreateAnimation("Translation")
                    move:SetOrder(1)
                    move:SetSmoothing("IN_OUT")
                    rookFrame.moveAnim = move
                end
                
                local offsetX = toX - fromX
                local offsetY = toY - fromY
                
                rookFrame.moveAnim:SetOffset(offsetX, offsetY)
                rookFrame.moveAnim:SetDuration(self.ANIMATION_DURATION)
                
                rookFrame.animGroup:SetScript("OnFinished", function()
                    rookFrame:Hide()
                    checkComplete()
                end)
                
                rookFrame.animGroup:Play()
                return
            end
        end
    end
    
    -- If rook animation failed, still call checkComplete
    checkComplete()
end

-- Format move as algebraic notation (verbose style: Ke1-e2 or Qd1xd7)
function DeltaChess.UI:FormatMoveNotation(move)
    if not move then return "" end
    
    local fromSquare = move:GetFromSquare()
    local toSquare = move:GetToSquare()
    local pieceChar = move:GetPiece() or "P"
    local isCapture = move:IsCapture()
    
    -- Get piece letter (uppercase, empty for pawn)
    local pieceLetter = pieceChar:upper()
    if pieceLetter == "P" then pieceLetter = "" end
    
    local notation = pieceLetter
    notation = notation .. fromSquare
    notation = notation .. (isCapture and "x" or "-")
    notation = notation .. toSquare
    return notation
end

--------------------------------------------------------------------------------
-- SHARED UI COMPONENT CREATION FUNCTIONS
--------------------------------------------------------------------------------

-- Get board participant info (who is "me" vs "opponent", colors, classes, flip)
-- Returns a table with: myName, opponentName, myChessColor, opponentChessColor, myClass, opponentClass, flipBoard
-- Get display name for a player (name is already the display name - BattleTag or character name)
function DeltaChess.UI:GetPlayerDisplayName(name)
    if not name then return "?" end
    
    -- Name is already the display name (BattleTag for BNet friends, character name with realm otherwise)
    return name
end

function DeltaChess.UI:GetBoardParticipants(board)
    local playerCharName, myPreferredName = DeltaChess:GetLocalPlayerInfo()
    local isVsComputer = board:OneOpponentIsEngine()
    local white = board:GetWhitePlayerName()
    local black = board:GetBlackPlayerName()
    local whiteClass = board:GetWhitePlayerClass()
    local blackClass = board:GetBlackPlayerClass()

    -- Stored color is set for computer games and for networked games.
    local playerColor = board:GetPlayerColor()
    if not playerColor and not isVsComputer then
        if white == playerCharName or white == myPreferredName then
            playerColor = COLOR.WHITE
        elseif black == playerCharName or black == myPreferredName then
            playerColor = COLOR.BLACK
        end
    end

    local flipBoard = playerColor == COLOR.BLACK
    
    -- Determine who is "me" and who is "opponent"
    local myName, opponentName, myChessColor, opponentChessColor, myClass, opponentClass
    if flipBoard then
        myName = myPreferredName  -- Always use BattleTag if available
        opponentName = white or "White"
        myChessColor = COLOR.BLACK
        opponentChessColor = COLOR.WHITE
        myClass = blackClass
        opponentClass = whiteClass
    else
        myName = myPreferredName  -- Always use BattleTag if available
        opponentName = black or "Black"
        myChessColor = COLOR.WHITE
        opponentChessColor = COLOR.BLACK
        myClass = whiteClass
        opponentClass = blackClass
    end
    
    return {
        myName = myName,
        opponentName = opponentName,
        myChessColor = myChessColor,
        opponentChessColor = opponentChessColor,
        myClass = myClass,
        opponentClass = opponentClass,
        flipBoard = flipBoard,
        playerColor = playerColor,
    }
end

-- Format display name (handles "Computer (engine - ELO)" format and BattleNet friends)
-- name: player name string (can be BattleTag if BNet friend)
-- board: optional board object for computer game detection
-- showCurrentChar: if true and name is BattleTag, show "BattleTag (CurrentChar-Realm)" format
function DeltaChess.UI:FormatDisplayName(name, board, showCurrentChar)
    if not name then return "?" end

    local display = name
    -- If name is a BattleTag (contains #) and showCurrentChar is requested, append current character
    if showCurrentChar and name:find("#") and DeltaChess.Bnet and DeltaChess.Bnet.GetCurrentCharacterForDisplay then
        local currentChar = DeltaChess.Bnet:GetCurrentCharacterForDisplay(name)
        if currentChar then
            display = name .. " (" .. currentChar .. ")"
        end
    end

    -- Check if this is a computer game and format accordingly
    local isVsComputer = board and board:OneOpponentIsEngine()
    local computerEngine = board and board:GetEngineId()
    local computerDifficulty = board and board:GetEngineElo()

    if isVsComputer and name == "Computer" and computerEngine then
        local engine = DeltaChessFramework.Engines:Get(computerEngine)
        local engineName = engine and engine.name or computerEngine
        display = "Computer (" .. engineName .. ")"
        local elo = computerDifficulty
        if not elo and DeltaChess.GetBoardSideElo then
            local playerColor = board:GetPlayerColor()
            elo = DeltaChess:GetBoardSideElo(board, playerColor == COLOR.WHITE and COLOR.BLACK or COLOR.WHITE)
        end
        return DeltaChess.AppendElo and DeltaChess:AppendElo(display, elo) or display
    end

    if board and DeltaChess.AppendElo and DeltaChess.GetBoardSideElo then
        local side = nil
        if name == board:GetWhitePlayerName() then
            side = COLOR.WHITE
        elseif name == board:GetBlackPlayerName() then
            side = COLOR.BLACK
        end
        if side then
            return DeltaChess:AppendElo(display, DeltaChess:GetBoardSideElo(board, side))
        end
    end

    return display
end

-- Create a player info bar (for top opponent bar or bottom player bar)
-- config: { parent, anchorFrame, anchorPoint, playerName, playerClass, chessColor, board, showClock, isTop }
-- Returns: { bar, nameText, capturedContainer, clock/thinkTime (if applicable) }
function DeltaChess.UI:CreatePlayerBar(config)
    local bar = config.bar
    if not bar then
        bar = CreateFrame("Frame", nil, config.parent, "DeltaChessPlayerBarTemplate")
        bar:SetSize(LABEL_SIZE + BOARD_SIZE, PLAYER_BAR_HEIGHT)
        bar:SetPoint(config.anchorPoint or "TOPLEFT", config.anchorFrame, config.anchorRelPoint or "TOPLEFT", config.offsetX or 0, config.offsetY or 0)
    end
    if bar.bg and not bar._colored then
        bar.bg:SetColorTexture(0.15, 0.15, 0.15, 0.8)
        bar._colored = true
    end

    local displayName = DeltaChess.UI:FormatDisplayName(config.playerName, config.board, true)
    local r, g, b = DeltaChess.UI:GetPlayerColor(config.playerName, config.playerClass)
    bar.nameText:SetTextColor(r, g, b)
    bar.nameText:SetText(displayName)

    local timeDisplay = bar.timeDisplay
    if config.showClock then
        if timeDisplay then timeDisplay:Show() end
    elseif timeDisplay then
        timeDisplay:Hide()
        timeDisplay = nil
    end

    return {
        bar = bar,
        nameText = bar.nameText,
        capturedContainer = bar.capturedContainer,
        timeDisplay = timeDisplay,
    }
end

-- Update top/bottom bar name labels and reassign clock/captured refs based on frame.flipBoard.
-- Call after toggling flipBoard so the bar at top shows the side at top of board (opponent when not flipped, player when flipped).
-- frame must have: flipBoard, myChessColor, topBarNameText, bottomBarNameText, topBarClock, bottomBarClock, topBarCapturedContainer, bottomBarCapturedContainer, and board or replayBoard.
function DeltaChess.UI:UpdatePlayerBarLabels(frame)
    local board = frame.board or frame.replayBoard
    if not board or not frame.topBarNameText or not frame.bottomBarNameText then return end
    local white = board:GetWhitePlayerName()
    local black = board:GetBlackPlayerName()
    local whiteClass = board:GetWhitePlayerClass()
    local blackClass = board:GetBlackPlayerClass()
    local myColor = frame.myChessColor
    local opponentColor = frame.opponentChessColor
    local playerName = (myColor == COLOR.WHITE) and white or black
    local playerClass = (myColor == COLOR.WHITE) and whiteClass or blackClass
    local opponentName = (opponentColor == COLOR.WHITE) and white or black
    local opponentClass = (opponentColor == COLOR.WHITE) and whiteClass or blackClass
    local playerDisplay = self:FormatDisplayName(playerName, board)
    local opponentDisplay = self:FormatDisplayName(opponentName, board)
    local pr, pg, pb = self:GetPlayerColor(playerName, playerClass)
    local oppR, oppG, oppB = self:GetPlayerColor(opponentName, opponentClass)
    if frame.flipBoard then
        frame.topBarNameText:SetText(playerDisplay)
        frame.topBarNameText:SetTextColor(pr, pg, pb)
        frame.bottomBarNameText:SetText(opponentDisplay)
        frame.bottomBarNameText:SetTextColor(oppR, oppG, oppB)
        frame.playerClock = frame.topBarClock
        frame.opponentClock = frame.bottomBarClock
        frame.playerCapturedContainer = frame.topBarCapturedContainer
        frame.opponentCapturedContainer = frame.bottomBarCapturedContainer
    else
        frame.topBarNameText:SetText(opponentDisplay)
        frame.topBarNameText:SetTextColor(oppR, oppG, oppB)
        frame.bottomBarNameText:SetText(playerDisplay)
        frame.bottomBarNameText:SetTextColor(pr, pg, pb)
        frame.playerClock = frame.bottomBarClock
        frame.opponentClock = frame.topBarClock
        frame.playerCapturedContainer = frame.bottomBarCapturedContainer
        frame.opponentCapturedContainer = frame.topBarCapturedContainer
    end
end

-- Wire the clock panel declared by DeltaChessClockConfigTemplate.
-- Sets on parent: clockCheck, timeSlider, timeValue, incSlider, incValue, and if showHandicap: handicapCheck, handicapSide, handicapSecondsSlider, handicapSecondsValue.
-- handicapSide is "challenger" or "opponent" (the side that gets less time).
function DeltaChess.UI:CreateClockConfigPanel(parent, config)
    local panel = parent.clockPanel or parent
    local showHandicap = config.showHandicap and true or false

    local function setCheckLabel(check, text)
        local label = check.text or check.Text
        if label then label:SetText(text) end
    end

    parent.clockCheck = panel.clockCheck
    parent.timeValue = panel.timeValue
    parent.timeSlider = panel.timeSlider
    parent.incValue = panel.incValue
    parent.incSlider = panel.incSlider

    local clockCheck = parent.clockCheck
    setCheckLabel(clockCheck, "Use Chess Clock")
    clockCheck:SetChecked(false)

    -- Clock settings container (hidden until checkbox is checked)
    local clockElements = {}

    local timeLabel = panel.timeLabel
    local timeValue = parent.timeValue
    timeValue:SetText("10")
    table.insert(clockElements, timeLabel)
    table.insert(clockElements, timeValue)

    local timeSlider = parent.timeSlider
    timeSlider:SetMinMaxValues(1, 60)
    timeSlider:SetValue(10)
    timeSlider:SetValueStep(1)
    timeSlider:SetObeyStepOnDrag(true)
    timeSlider.Low:SetText("1")
    timeSlider.High:SetText("60")
    timeSlider:SetScript("OnValueChanged", function(self, value)
        local minutes = math.floor(value)
        timeValue:SetText(tostring(minutes))
        -- Dynamically update handicap seconds slider max to match clock time
        if parent.handicapSecondsSlider then
            local maxSec = minutes * 60
            parent.handicapSecondsSlider:SetMinMaxValues(0, maxSec)
            parent.handicapSecondsSlider.High:SetText(tostring(maxSec))
            if parent.handicapSecondsSlider:GetValue() > maxSec then
                parent.handicapSecondsSlider:SetValue(maxSec)
            end
        end
    end)
    table.insert(clockElements, timeSlider)

    local incLabel = panel.incLabel
    local incValue = parent.incValue
    incValue:SetText("0")
    table.insert(clockElements, incLabel)
    table.insert(clockElements, incValue)

    local incSlider = parent.incSlider
    incSlider:SetMinMaxValues(0, 30)
    incSlider:SetValue(0)
    incSlider:SetValueStep(1)
    incSlider:SetObeyStepOnDrag(true)
    incSlider.Low:SetText("0")
    incSlider.High:SetText("30")
    incSlider:SetScript("OnValueChanged", function(self, value)
        incValue:SetText(tostring(math.floor(value)))
    end)
    table.insert(clockElements, incSlider)

    local handicapElements = {}
    local handicapCheck

    if showHandicap then
        parent.handicapCheck = panel.handicapCheck
        parent.handicapSecondsValue = panel.handicapSecondsValue
        parent.handicapSecondsSlider = panel.handicapSecondsSlider
        parent.handicapSideDropdown = panel.handicapDropdown

        handicapCheck = parent.handicapCheck
        setCheckLabel(handicapCheck, "Handicap (one side gets less time)")
        handicapCheck:SetChecked(false)
        table.insert(clockElements, handicapCheck)

        local handicapSideLabel = panel.handicapSideLabel
        table.insert(handicapElements, handicapSideLabel)

        parent.handicapSide = "challenger"
        local handicapDropdown = parent.handicapSideDropdown
        UIDropDownMenu_SetWidth(handicapDropdown, 300)
        UIDropDownMenu_Initialize(handicapDropdown, function(self, level)
            local info = UIDropDownMenu_CreateInfo()
            for _, side in ipairs({ "challenger", "opponent" }) do
                info.text = side:sub(1, 1):upper() .. side:sub(2)
                info.value = side
                info.checked = (parent.handicapSide == side)
                info.func = function()
                    parent.handicapSide = side
                    UIDropDownMenu_SetText(handicapDropdown, side:sub(1, 1):upper() .. side:sub(2))
                end
                UIDropDownMenu_AddButton(info)
            end
        end)
        UIDropDownMenu_SetText(handicapDropdown, "Challenger")
        table.insert(handicapElements, handicapDropdown)

        local handicapSecLabel = panel.handicapSecLabel
        local handicapSecondsValue = parent.handicapSecondsValue
        handicapSecondsValue:SetText("0")
        table.insert(handicapElements, handicapSecLabel)
        table.insert(handicapElements, handicapSecondsValue)

        local initialMaxSec = math.floor(timeSlider:GetValue()) * 60
        local handicapSecondsSlider = parent.handicapSecondsSlider
        handicapSecondsSlider:SetMinMaxValues(0, initialMaxSec)
        handicapSecondsSlider:SetValue(0)
        handicapSecondsSlider:SetValueStep(1)
        handicapSecondsSlider:SetObeyStepOnDrag(true)
        handicapSecondsSlider.Low:SetText("0")
        handicapSecondsSlider.High:SetText(tostring(initialMaxSec))
        handicapSecondsSlider:SetScript("OnValueChanged", function(self, value)
            handicapSecondsValue:SetText(tostring(math.floor(value)))
        end)
        table.insert(handicapElements, handicapSecondsSlider)
    end

    -- Helper to show/hide a list of elements
    local function setElementsShown(elements, shown)
        for _, el in ipairs(elements) do
            if el.SetShown then
                el:SetShown(shown)
            elseif shown then
                el:Show()
            else
                el:Hide()
            end
        end
    end

    -- Height contributions for each collapsible section (sum of addY calls)
    -- Clock settings: 40 (gap) + 25 (timeLabel) + 45 (timeSlider) + 25 (incLabel) + 45 (incSlider) = 180
    local clockSettingsH = 150
    -- Handicap checkbox row (part of clockElements): 30
    if showHandicap then clockSettingsH = clockSettingsH + 30 end
    -- Handicap settings: 25 (sideLabel) + 30 (dropdown) + 25 (minLabel) + 45 (minutesSlider) = 125
    local handicapSettingsH = showHandicap and 115 or 0

    local onResize = config.onResize  -- optional callback: function(extraHeight)

    -- Unified layout update: shows/hides elements and calls onResize with total extra height
    parent.UpdateClockLayout = function()
        local clockChecked = clockCheck:GetChecked()
        setElementsShown(clockElements, clockChecked)

        local handicapChecked = false
        if not clockChecked then
            setElementsShown(handicapElements, false)
        elseif handicapCheck then
            handicapChecked = handicapCheck:GetChecked()
            setElementsShown(handicapElements, handicapChecked)
        end

        if onResize then
            local extra = 0
            if clockChecked then
                extra = extra + clockSettingsH
                if handicapChecked then
                    extra = extra + handicapSettingsH
                end
            end
            onResize(extra)
        end
    end

    clockCheck:SetScript("OnClick", function() parent.UpdateClockLayout() end)
    if handicapCheck then
        handicapCheck:SetScript("OnClick", function() parent.UpdateClockLayout() end)
    end

    -- Start with everything hidden (checkboxes default to unchecked)
    parent.UpdateClockLayout()
end

-- Bind a DeltaChessMoveHistoryTemplate. Returns the scroll widgets the board and replay use.
function DeltaChess.UI:BindMoveHistory(history, width, height)
    history.historyBg:SetSize(width, height)
    history.historyBg:SetColorTexture(0.1, 0.1, 0.1, 0.8)

    local scroll = history.scrollFrame
    local child = scroll:GetScrollChild() or scroll.scrollChild
    if child and scroll:GetScrollChild() ~= child then
        scroll:SetScrollChild(child)
    end
    child:SetSize(width - 35, 500)

    local historyText = child.historyText
    if not historyText then
        for _, region in ipairs({ child:GetRegions() }) do
            if region.GetObjectType and region:GetObjectType() == "FontString" then
                historyText = region
                child.historyText = region
                break
            end
        end
    end
    historyText:SetWidth(width - 40)
    historyText:SetJustifyH("LEFT")
    historyText:SetSpacing(2)

    return {
        scrollFrame = scroll,
        scrollChild = child,
        historyText = historyText,
        label = history.label,
        historyBg = history.historyBg,
        rows = {},
    }
end

-- Move list rows: "12.  Nf3  Nc6" on the left, and on the right two stacked
-- bars with the seconds each side spent on that move (white on top).
local MOVE_ROW_HEIGHT = 20
local TIME_BAR_MAX_WIDTH = 40
local TIME_BAR_HEIGHT = 5
local TIME_COLORS = {
    white = { 0.9, 0.9, 0.9, 1 },
    black = { 0.45, 0.45, 0.45, 1 },
}

--- Format seconds for the move list: one decimal, e.g. "4.2".
function DeltaChess.UI:FormatMoveSeconds(seconds)
    return string.format("%.1f", seconds or 0)
end

--- Bar width in pixels for a move time, relative to the longest move shown.
function DeltaChess.UI:MoveTimeBarWidth(seconds, longest)
    if not seconds or seconds <= 0 or not longest or longest <= 0 then return 1 end
    return math.max(1, math.floor(seconds / longest * TIME_BAR_MAX_WIDTH + 0.5))
end

local function smallFont(fontString, size)
    local font, _, flags = fontString:GetFont()
    if font then fontString:SetFont(font, size, flags) end
end

local function CreateTimeLine(row, colorKey, yOffset)
    local line = {}
    line.bar = row:CreateTexture(nil, "ARTWORK")
    line.bar:SetHeight(TIME_BAR_HEIGHT)
    line.bar:SetPoint("TOPLEFT", row, "TOPLEFT", row.timeLeft, yOffset - 2)
    line.bar:SetColorTexture(unpack(TIME_COLORS[colorKey]))
    line.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    smallFont(line.text, 8)
    line.text:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, yOffset)
    line.text:SetJustifyH("RIGHT")
    return line
end

local function CreateMoveRow(parent, width)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width, MOVE_ROW_HEIGHT)
    row.timeLeft = width - TIME_BAR_MAX_WIDTH - 30
    row.number = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    row.number:SetPoint("LEFT", row, "LEFT", 0, 0)
    row.number:SetWidth(22)
    row.number:SetJustifyH("LEFT")
    row.number:SetTextColor(0.67, 0.67, 0.67)
    row.white = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    row.white:SetPoint("LEFT", row, "LEFT", 22, 0)
    row.white:SetJustifyH("LEFT")
    row.black = row:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    row.black:SetPoint("LEFT", row, "LEFT", 22 + (row.timeLeft - 22) / 2, 0)
    row.black:SetJustifyH("LEFT")
    row.whiteTime = CreateTimeLine(row, "white", -1)
    row.blackTime = CreateTimeLine(row, "black", -10)
    return row
end

local function SetTimeLine(line, seconds, longest)
    if seconds == nil then
        line.bar:Hide()
        line.text:Hide()
        return
    end
    line.bar:SetWidth(DeltaChess.UI:MoveTimeBarWidth(seconds, longest))
    line.bar:Show()
    line.text:SetText(DeltaChess.UI:FormatMoveSeconds(seconds))
    line.text:Show()
end

--- Fill the move list with one row per full move.
-- @param info table returned by BindMoveHistory
-- @param moves array of BoardMove objects
-- @param durations array of seconds per move (same order), or nil to hide times
-- @param highlightIndex optional move index to highlight (replay)
function DeltaChess.UI:RenderMoveList(info, moves, durations, highlightIndex)
    if not info or not info.scrollChild then return end
    if info.historyText then info.historyText:SetText("") end
    local width = info.scrollChild:GetWidth()
    local longest = 0
    for i = 1, #moves do
        local d = durations and durations[i]
        if d and d > longest then longest = d end
    end
    local rowCount = math.ceil(#moves / 2)
    for r = 1, rowCount do
        local row = info.rows[r]
        if not row then
            row = CreateMoveRow(info.scrollChild, width)
            row:SetPoint("TOPLEFT", info.scrollChild, "TOPLEFT", 0, -(r - 1) * MOVE_ROW_HEIGHT)
            info.rows[r] = row
        end
        local wi, bi = r * 2 - 1, r * 2
        local function san(i)
            if not moves[i] then return "" end
            local text = self:FormatMoveAlgebraic(moves[i])
            if highlightIndex and i == highlightIndex then
                text = "|cFFFFFF00[" .. text .. "]|r"
            end
            return text
        end
        row.number:SetText(r .. ".")
        row.white:SetText(san(wi))
        row.black:SetText(san(bi))
        SetTimeLine(row.whiteTime, durations and moves[wi] and durations[wi], longest)
        SetTimeLine(row.blackTime, durations and moves[bi] and durations[bi], longest)
        row:Show()
    end
    for r = rowCount + 1, #info.rows do
        info.rows[r]:Hide()
    end
    info.scrollChild:SetHeight(math.max(100, rowCount * MOVE_ROW_HEIGHT))
end

-- Format move history text from moves array
function DeltaChess.UI:FormatMoveHistoryText(moves, highlightIndex)
    local historyStr = ""
    for i, move in ipairs(moves) do
        if i % 2 == 1 then
            historyStr = historyStr .. "|cFFAAAAAA" .. math.ceil(i / 2) .. ".|r "
        end
        
        local notation = DeltaChess.UI:FormatMoveAlgebraic(move)
        
        -- Highlight current move if specified
        if highlightIndex and i == highlightIndex then
            notation = "|cFFFFFF00[" .. notation .. "]|r"
        end
        
        historyStr = historyStr .. notation .. " "
        
        if i % 2 == 0 then
            historyStr = historyStr .. "\n"
        end
    end
    return historyStr
end

--------------------------------------------------------------------------------
-- GAME BOARD (for active games)
--------------------------------------------------------------------------------

-- Piece values for material calculation (from framework)
local PIECE_VALUES = DeltaChessFramework.Board.PIECE_VALUES

-- Get class color for a player name (returns r, g, b)
-- savedClass: optional class token (e.g., "WARRIOR") for when player is offline
function DeltaChess.UI:GetPlayerColor(playerName, savedClass)
    if playerName == "Computer" then
        return 0.7, 0.7, 0.7 -- Gray for computer
    end
    
    -- If it's a BattleTag (contains #), we can't get class from UnitClass, use default
    if playerName and playerName:find("#") then
        return 1, 0.82, 0 -- Gold default
    end
    
    -- If savedClass is provided, use it directly
    if savedClass and RAID_CLASS_COLORS[savedClass] then
        local color = RAID_CLASS_COLORS[savedClass]
        return color.r, color.g, color.b
    end
    
    -- Try to get class from name (only works if player is nearby/cached)
    local name = playerName:match("^([^%-]+)")
    if name then
        local _, class = UnitClass(name)
        if class and RAID_CLASS_COLORS[class] then
            local color = RAID_CLASS_COLORS[class]
            return color.r, color.g, color.b
        end
    end
    
    return 1, 0.82, 0 -- Gold default
end

-- Update captured pieces display with small icons
-- Reuses regions to avoid accumulation and recursive layout updates
function DeltaChess.UI:UpdateCapturedPieces(container, capturedPieces, capturedColor, advantage)
    container._capturedTextures = container._capturedTextures or {}
    container._capturedFontStrings = container._capturedFontStrings or {}
    local texPool = container._capturedTextures
    local strPool = container._capturedFontStrings
    for _, r in ipairs(texPool) do if r and r.Hide then r:Hide() end end
    for _, r in ipairs(strPool) do if r and r.Hide then r:Hide() end end
    
    local texIdx, strIdx = 1, 1
    local function getTex()
        local r = texPool[texIdx]
        if not r then r = container:CreateTexture(nil, "OVERLAY"); texPool[texIdx] = r end
        texIdx = texIdx + 1
        return r
    end
    local function getStr()
        local r = strPool[strIdx]
        if not r then r = container:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); strPool[strIdx] = r end
        strIdx = strIdx + 1
        return r
    end
    
    if not capturedPieces or #capturedPieces == 0 then
        if advantage and advantage > 0 then
            local advText = getStr()
            advText:ClearAllPoints()
            advText:SetPoint("LEFT", container, "LEFT", 0, 0)
            advText:SetText("|cFF00FF00+" .. advantage .. "|r")
            advText:Show()
        end
        return
    end
    
    -- capturedPieces is now an array of piece characters
    local sorted = {}
    for _, pieceChar in ipairs(capturedPieces) do table.insert(sorted, pieceChar) end
    table.sort(sorted, function(a, b) return (PIECE_VALUES[a] or 0) > (PIECE_VALUES[b] or 0) end)
    
    local xOffset = 0
    for _, pieceChar in ipairs(sorted) do
        local texturePath = DeltaChess.UI:GetPieceTexture(pieceChar)
        if texturePath then
            local tex = getTex()
            tex:ClearAllPoints()
            tex:SetSize(CAPTURED_PIECE_SIZE, CAPTURED_PIECE_SIZE)
            tex:SetPoint("LEFT", container, "LEFT", xOffset, 0)
            tex:SetTexture(texturePath)
            tex:Show()
            xOffset = xOffset + CAPTURED_PIECE_SIZE - 4
        end
    end
    
    if advantage and advantage > 0 then
        local advText = getStr()
        advText:ClearAllPoints()
        advText:SetPoint("LEFT", container, "LEFT", xOffset + 5, 0)
        advText:SetText("|cFF00FF00+" .. advantage .. "|r")
        advText:Show()
    end
end

-- Format move in standard algebraic notation
-- Supports both BoardMove objects (with methods) and raw move tables
function DeltaChess.UI:FormatMoveAlgebraic(move)
    if not move then return "" end
    
    -- Handle castling
    local isCheck = move:IsCheck()
    
    if move:IsKingsideCastle() then
        local notation = "O-O"
        if isCheck then notation = notation .. "+" end
        return notation
    elseif move:IsQueensideCastle() then
        local notation = "O-O-O"
        if isCheck then notation = notation .. "+" end
        return notation
    end
    
    -- Get squares
    local fromSquare = move:GetFromSquare()
    local toSquare = move:GetToSquare()
    
    -- Build notation
    local notation = ""
    
    -- Get piece symbol
    local pieceChar = move:GetPiece()
    if pieceChar then
        local pieceSymbols = { K = "K", Q = "Q", R = "R", B = "B", N = "N", k = "K", q = "Q", r = "R", b = "B", n = "N" }
        notation = pieceSymbols[pieceChar] or ""
    end
    
    -- Check if capture
    local isCapture = move:IsCapture()
    
    -- For pawn captures, include the from-file
    if notation == "" and isCapture then
        notation = fromSquare:sub(1, 1)
    end
    
    -- Add capture symbol
    if isCapture then
        notation = notation .. "x"
    end
    
    -- Destination square
    notation = notation .. toSquare
    
    -- Promotion
    local promotion = move:GetPromotion()
    if promotion then
        local promSymbols = { q = "Q", r = "R", b = "B", n = "N" }
        notation = notation .. "=" .. (promSymbols[promotion] or "Q")
    end
    
    -- Check indicator
    if isCheck then
        notation = notation .. "+"
    end
    
    return notation
end

-- Show chess board for a game
function DeltaChess.UI:WireBoardFrame(frame)
    local totalWidth = LABEL_SIZE + BOARD_SIZE + 15 + RIGHT_PANEL_WIDTH + 15
    local totalHeight = 30 + PLAYER_BAR_HEIGHT + BOARD_SIZE + LABEL_SIZE + PLAYER_BAR_HEIGHT + 10
    local compactWidth = LABEL_SIZE + BOARD_SIZE + 15

    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetFrameLevel(250)
    DeltaChess:MakeDraggable(frame, function(self)
        self:StopMovingOrSizing()
        if DeltaChess.db and DeltaChess.db.settings then
            local point, _, relativePoint, xOfs, yOfs = self:GetPoint(1)
            if point then
                DeltaChess.db.settings.boardPosition = { point = point, relativePoint = relativePoint, x = xOfs, y = yOfs }
            end
        end
    end)
    -- Closing pauses a computer game only on the player's turn. On the computer's
    -- turn the search keeps running; the game pauses after that move is played,
    -- unless a queued premove continues it. A premove already waiting to fire
    -- (the short delay after the computer moved) is left to play out.
    frame:SetScript("OnHide", function(self)
        local brd = DeltaChess.GetBoard(self.gameId)
        if not brd or not brd:OneOpponentIsEngine() or not brd:IsActive() then return end
        if DeltaChess.AI:IsComputersTurn(brd) then return end
        if brd:GetPremove() then return end
        brd:PauseGame()
    end)
    if frame.CloseButton then
        frame.CloseButton:SetScript("OnClick", function()
            frame:Hide()
        end)
    end

    frame.minimizeBtn:SetScript("OnClick", function()
        frame.isMinimized = not frame.isMinimized
        if DeltaChess.db and DeltaChess.db.settings then
            DeltaChess.db.settings.boardMinimized = frame.isMinimized
        end
        if frame.isMinimized then
            frame.rightPanel:Hide()
            frame:SetSize(compactWidth, totalHeight)
            frame:SetScale(0.75)
            frame.minimizeBtn:SetText("+")
        else
            frame.rightPanel:Show()
            frame:SetSize(totalWidth, totalHeight)
            frame:SetScale(1)
            frame.minimizeBtn:SetText("−")
        end
    end)
    frame.flipButton:SetScript("OnClick", function()
        frame.flipBoard = not frame.flipBoard
        DeltaChess.UI:RecreateBoardSquares(frame, true)
        DeltaChess.UI:AttachSquareHandlers(frame)
        DeltaChess.UI:UpdatePlayerBarLabels(frame)
        DeltaChess.UI:UpdateBoard(frame)
    end)

    local historyHeight = PLAYER_BAR_HEIGHT + BOARD_SIZE + LABEL_SIZE + PLAYER_BAR_HEIGHT - 70
    local historyInfo = self:BindMoveHistory(frame.rightPanel.history, RIGHT_PANEL_WIDTH, historyHeight)
    frame.historyInfo = historyInfo
    frame.historyText = historyInfo.historyText
    frame.historyScrollChild = historyInfo.scrollChild
    frame.historyScroll = historyInfo.scrollFrame
    frame.turnLabel = frame.rightPanel.turnLabel
    frame.resignButton = frame.rightPanel.resignButton
    frame.drawButton = frame.rightPanel.drawButton
    frame.closeButton = frame.rightPanel.closeButton

    if frame.waitingOverlay and frame.waitingOverlay.bg then
        frame.waitingOverlay.bg:SetColorTexture(0, 0, 0, 0.5)
    end
    frame._wired = true
end

function DeltaChess:ShowChessBoard(gameId)
    local board = DeltaChess.GetBoard(gameId)
    if not board then
        self:Print("Game not found!")
        return
    end
    
    -- Resume counting for computer game when opening
    local isVsComputer = board:OneOpponentIsEngine()
    if isVsComputer and board:IsPaused() then
        board:ContinueGame()
    end

    -- Start AI when it's the computer's turn (new game or resume).
    -- MakeMove ignores a game that is already searching, so reopening the
    -- board during a move does not start a second one.
    if isVsComputer and board:IsActive() then
        local aiColor = board:GetEnginePlayerColor()
        local currentTurn = board:IsWhiteToMove() and COLOR.WHITE or COLOR.BLACK
        if currentTurn == aiColor then
            DeltaChess.AI:MakeMove(gameId, 500)
        end
    end

    local frame = ChessBoardFrame
    if not frame._wired then
        self.UI:WireBoardFrame(frame)
    end
    -- Hide a different board, or this one only when switching games, so reopening
    -- the same computer game does not pause the clock we just resumed.
    if DeltaChess.UI.activeFrame and DeltaChess.UI.activeFrame ~= frame and DeltaChess.UI.activeFrame:IsShown() then
        DeltaChess.UI.activeFrame:Hide()
    end
    if frame:IsShown() and frame.gameId and frame.gameId ~= gameId then
        frame:Hide()
    end
    
    -- Get participant info using shared helper
    local participants = DeltaChess.UI:GetBoardParticipants(board)
    local myName = participants.myName
    local opponentName = participants.opponentName
    local myChessColor = participants.myChessColor
    local opponentChessColor = participants.opponentChessColor
    local myClass = participants.myClass
    local opponentClass = participants.opponentClass
    local flipBoard = participants.flipBoard
    local playerColor = participants.playerColor
    local white = board:GetWhitePlayerName()
    local black = board:GetBlackPlayerName()
    
    local totalWidth = LABEL_SIZE + BOARD_SIZE + 15 + RIGHT_PANEL_WIDTH + 15
    local totalHeight = 30 + PLAYER_BAR_HEIGHT + BOARD_SIZE + LABEL_SIZE + PLAYER_BAR_HEIGHT + 10
    local compactWidth = LABEL_SIZE + BOARD_SIZE + 15

    local pos = DeltaChess.db and DeltaChess.db.settings and DeltaChess.db.settings.boardPosition
    frame:ClearAllPoints()
    if pos and pos.point and pos.relativePoint and pos.x and pos.y then
        frame:SetPoint(pos.point, UIParent, pos.relativePoint, pos.x, pos.y)
    else
        frame:SetPoint("CENTER")
    end
    frame.TitleText:SetText("DeltaChess")

    frame.gameId = gameId
    frame.board = board
    frame.selectedSquare = nil
    frame.validMoves = {}
    frame._drag = nil
    if frame._dragGhost then
        frame._dragGhost:Hide()
    end
    if frame.waitingOverlay then
        frame.waitingOverlay:Hide()
    end
    frame.flipBoard = flipBoard
    frame.playerColor = playerColor
    frame.myChessColor = myChessColor
    frame.opponentChessColor = opponentChessColor
    frame.gameEndShown = false
    frame._lastHistoryStr = nil
    frame.isVsComputer = isVsComputer
    frame.white = white
    frame.black = black

    local opponentBarInfo = DeltaChess.UI:CreatePlayerBar({
        bar = frame.topBar,
        playerName = opponentName,
        playerClass = opponentClass,
        board = board,
        showClock = true,
        chessColor = opponentChessColor,
    })
    frame.topBarNameText = opponentBarInfo.nameText
    frame.topBarClock = opponentBarInfo.timeDisplay
    frame.topBarCapturedContainer = opponentBarInfo.capturedContainer
    frame.opponentCapturedContainer = opponentBarInfo.capturedContainer
    frame.opponentCapturedColor = myChessColor
    frame.opponentClock = opponentBarInfo.timeDisplay
    frame.opponentClockColor = opponentChessColor

    DeltaChess.UI:RecreateBoardSquares(frame, true)
    DeltaChess.UI:AttachSquareHandlers(frame)

    local playerBarInfo = DeltaChess.UI:CreatePlayerBar({
        bar = frame.bottomBar,
        playerName = myName,
        playerClass = myClass,
        board = board,
        showClock = true,
        chessColor = myChessColor,
    })
    frame.bottomBarNameText = playerBarInfo.nameText
    frame.bottomBarClock = playerBarInfo.timeDisplay
    frame.bottomBarCapturedContainer = playerBarInfo.capturedContainer
    frame.playerCapturedContainer = playerBarInfo.capturedContainer
    frame.playerCapturedColor = opponentChessColor
    frame.playerClock = playerBarInfo.timeDisplay
    frame.playerClockColor = myChessColor
    
    -- Restore saved minimized state when opening the board
    frame.isMinimized = (DeltaChess.db and DeltaChess.db.settings and DeltaChess.db.settings.boardMinimized) or false
    if frame.isMinimized then
        frame.rightPanel:Hide()
        frame:SetSize(compactWidth, totalHeight)
        frame:SetScale(0.75)
        frame.minimizeBtn:SetText("+")
    else
        frame.rightPanel:Show()
        frame:SetSize(totalWidth, totalHeight)
        frame:SetScale(1)
        frame.minimizeBtn:SetText("−")
    end
    
    -- Update the board display
    DeltaChess.UI:UpdateBoard(frame)

    frame:Show()
    
    -- Store frame reference
    DeltaChess.UI.activeFrame = frame
    
    -- Check if there's a pending ACK for this game and show waiting overlay
    if not isVsComputer and DeltaChess:IsBoardLocked(gameId) then
        DeltaChess.UI:ShowWaitingOverlay(frame, true)
    end
end

-- Update board with optional animation for the last move.
-- If animateLastMove is true and there's a last move, animate the piece movement.
-- A hidden window still refreshes (clocks, premoves) but does not spawn the
-- floating piece, which would show above a closed board. Same for both
-- computer and player games.
function DeltaChess.UI:UpdateBoardAnimated(frame, animateLastMove)
    if not frame then return end
    if animateLastMove and frame.IsShown and not frame:IsShown() then
        animateLastMove = false
    end
    if not animateLastMove then
        self:UpdateBoard(frame)
        return
    end
    
    -- Restore any pieces that were hidden by a previous interrupted animation
    if frame._hiddenPieces then
        for _, info in ipairs(frame._hiddenPieces) do
            if info.texture then
                info.texture:SetAlpha(1)
            end
        end
    end
    frame._hiddenPieces = {} -- Reset for this animation
    
    local board = DeltaChess.GetBoard(frame.gameId)
    if not board then
        self:UpdateBoard(frame)
        return
    end
    local lastMove = board:GetLastMove()
    
    if not lastMove then
        self:UpdateBoard(frame)
        return
    end
    
    -- Extract move squares using BoardMove methods
    local fromSquare = lastMove:GetFromSquare()
    local toSquare = lastMove:GetToSquare()
    
    if not fromSquare or fromSquare == "" or not toSquare or toSquare == "" then
        self:UpdateBoard(frame)
        return
    end
    
    -- Get the piece that was moved (it's now at the destination)
    local piece = DeltaChess.GetPieceAt(board, toSquare)
    if not piece then
        self:UpdateBoard(frame)
        return
    end
    
    -- Store current piece positions for animation
    -- We need to show the board state BEFORE the move for animation
    local destSquareFrame = frame.squares[toSquare]
    
    -- For castling, also get rook positions
    local rookFromSquare, rookToSquare, rookPiece
    if lastMove:IsCastle() then
        local isWhite = DeltaChessFramework.Board.IsPieceColor(piece, COLOR.WHITE)
        if lastMove:IsKingsideCastle() then
            rookFromSquare = isWhite and "h1" or "h8"
            rookToSquare = isWhite and "f1" or "f8"
        else -- queenside
            rookFromSquare = isWhite and "a1" or "a8"
            rookToSquare = isWhite and "d1" or "d8"
        end
        rookPiece = DeltaChess.GetPieceAt(board, rookToSquare)
    end
    
    -- Hide destination pieces BEFORE updating board (set alpha to 0)
    -- This prevents the brief flash of the piece at destination
    if destSquareFrame and destSquareFrame.pieceTexture then
        destSquareFrame.pieceTexture:SetAlpha(0)
        table.insert(frame._hiddenPieces, {texture = destSquareFrame.pieceTexture})
    end
    
    local rookDestSquareFrame
    if lastMove:IsCastle() and rookToSquare then
        rookDestSquareFrame = frame.squares[rookToSquare]
        if rookDestSquareFrame and rookDestSquareFrame.pieceTexture then
            rookDestSquareFrame.pieceTexture:SetAlpha(0)
            table.insert(frame._hiddenPieces, {texture = rookDestSquareFrame.pieceTexture})
        end
    end
    
    -- Update the board display (destination pieces are invisible due to alpha=0)
    self:UpdateBoard(frame)
    
    -- Ensure alpha is still 0 after UpdateBoard (in case it reset)
    if destSquareFrame and destSquareFrame.pieceTexture then
        destSquareFrame.pieceTexture:SetAlpha(0)
    end
    if rookDestSquareFrame and rookDestSquareFrame.pieceTexture then
        rookDestSquareFrame.pieceTexture:SetAlpha(0)
    end
    
    if lastMove:IsCastle() and rookPiece then
        -- Animate castling (both king and rook)
        self:AnimateCastling(frame, fromSquare, toSquare,
            rookFromSquare, rookToSquare,
            piece, rookPiece,
            function()
                -- Restore alpha after animation (also clears tracking)
                if destSquareFrame and destSquareFrame.pieceTexture then
                    destSquareFrame.pieceTexture:SetAlpha(1)
                end
                if rookDestSquareFrame and rookDestSquareFrame.pieceTexture then
                    rookDestSquareFrame.pieceTexture:SetAlpha(1)
                end
                frame._hiddenPieces = nil
            end)
    elseif lastMove:IsCastle() then
        -- Fallback: just restore alpha
        if destSquareFrame and destSquareFrame.pieceTexture then
            destSquareFrame.pieceTexture:SetAlpha(1)
        end
        if rookDestSquareFrame and rookDestSquareFrame.pieceTexture then
            rookDestSquareFrame.pieceTexture:SetAlpha(1)
        end
        frame._hiddenPieces = nil
    else
        -- Regular move animation
        self:AnimatePieceMove(frame, fromSquare, toSquare, piece,
            function()
                -- Restore alpha after animation (also clears tracking)
                if destSquareFrame and destSquareFrame.pieceTexture then
                    destSquareFrame.pieceTexture:SetAlpha(1)
                end
                frame._hiddenPieces = nil
            end)
    end
end

-- Update board display
function DeltaChess.UI:UpdateBoard(frame)
    local board = DeltaChess.GetBoard(frame.gameId)
    if not board then return end

    frame.board = board  -- keep frame in sync with current board instance
    local Board = DeltaChessFramework.Board

    -- Pre-move markers / auto-play (defined further down, so guard for load order)
    if self.RefreshPremove then self:RefreshPremove(frame, board) end
    
    -- Find kings and check if in check
    local whiteKingSquare, blackKingSquare = nil, nil
    for row = 1, 8 do
        for col = 1, 8 do
            local uci = Board.ToSquare(row, col)
            local piece = DeltaChess.GetPieceAt(board, uci)
            if piece == "K" then
                whiteKingSquare = uci
            elseif piece == "k" then
                blackKingSquare = uci
            end
        end
    end
    
    -- Check detection - only current side can be in check
    local currentTurn = board:GetCurrentTurn()
    local whiteInCheck = (currentTurn == COLOR.WHITE) and board:InCheck()
    local blackInCheck = (currentTurn == COLOR.BLACK) and board:InCheck()
    
    -- Last move for highlight (from/to squares)
    local lastMove = board:GetLastMove()
    local lastMoveFrom, lastMoveTo
    if lastMove then
        lastMoveFrom = lastMove:GetFromSquare()
        lastMoveTo = lastMove:GetToSquare()
    end
    
    -- Update squares
    for row = 1, 8 do
        for col = 1, 8 do
            local uci = Board.ToSquare(row, col)
            local square = frame.squares[uci]
            local piece = DeltaChess.GetPieceAt(board, uci)
            
            -- Reset indicators
            if square.checkIndicator then square.checkIndicator:Hide() end
            if square.highlight then square.highlight:Hide() end
            if square.validMove then square.validMove:Hide() end
            
            -- Last move: subtle yellow highlight, respecting light/dark squares
            local isLastMoveSquare = (uci == lastMoveFrom or uci == lastMoveTo)
            if isLastMoveSquare then
                if square.isLightSquare then
                    square.bg:SetColorTexture(0.96, 0.94, 0.72, 1)
                else
                    square.bg:SetColorTexture(0.72, 0.6, 0.28, 1)
                end
            else
                if square.isLightSquare then
                    square.bg:SetColorTexture(0.9, 0.9, 0.8, 1)
                else
                    square.bg:SetColorTexture(0.6, 0.4, 0.2, 1)
                end
            end
            
            -- Show check indicator on king's square
            if square.checkIndicator then
                if whiteInCheck and uci == whiteKingSquare then
                    square.checkIndicator:Show()
                elseif blackInCheck and uci == blackKingSquare then
                    square.checkIndicator:Show()
                end
            end
            
            if piece then
                local texturePath = DeltaChess.UI:GetPieceTexture(piece)
                if texturePath then
                    square.pieceTexture:SetTexture(texturePath)
                    square.pieceTexture:Show()
                end
            else
                square.pieceTexture:Hide()
            end
        end
    end

    -- Restore selection highlight and valid moves (UpdateBoard clears them above)
    -- Don't restore when game has ended - no moves to make
    if not board:IsEnded() and frame.selectedSquare and frame.validMoves then
        local selectedSquareFrame = frame.squares[frame.selectedSquare]
        if selectedSquareFrame and selectedSquareFrame.highlight then
            selectedSquareFrame.highlight:Show()
            for _, move in ipairs(frame.validMoves) do
                local moveSquareFrame = frame.squares[move.square]
                if moveSquareFrame and moveSquareFrame.validMove then
                    moveSquareFrame.validMove:Show()
                end
            end
        end
    end
    
    -- Get game metadata
    local isVsComputer = board:OneOpponentIsEngine()
    local settings = board:GetGameMeta("settings") or {}
    local white = board:GetWhitePlayerName()
    local black = board:GetBlackPlayerName()
    
    -- Update Pause/Unpause button state for human games (skip when game has ended)
    if frame.closeButton and not isVsComputer and not board:IsEnded() then
        if board:IsPaused() then
            frame.closeButton:SetText("Unpause")
            frame.closeButton:Enable()
            frame.closeButton:SetScript("OnClick", function()
                DeltaChess:RequestUnpause(frame.gameId)
            end)
        else
            frame.closeButton:SetText("Pause")
            frame.closeButton:Enable()
            frame.closeButton:SetScript("OnClick", function()
                DeltaChess:RequestPause(frame.gameId)
            end)
        end
    end
    
    -- Update turn indicator
    if frame.turnLabel then
        frame.turnLabel:SetText(DeltaChess.UI:GetGameStatusText(board))
    end
    
    -- Calculate material advantage
    local myColor = frame.myChessColor
    local opponentColor = frame.opponentChessColor
    local myAdvantage = board:CalculateMaterialAdvantage(myColor)
    local capturedByWhite = board:GetCapturedPiecesWhite()
    local capturedByBlack = board:GetCapturedPiecesBlack()
    
    -- Update captured pieces display with icons
    
    -- My captured pieces (what I captured from opponent - show opponent's color pieces)
    local myCaptured = myColor == COLOR.WHITE and capturedByWhite or capturedByBlack
    if frame.playerCapturedContainer then
        DeltaChess.UI:UpdateCapturedPieces(frame.playerCapturedContainer, myCaptured, 
            frame.playerCapturedColor, myAdvantage > 0 and myAdvantage or nil)
    end
    
    -- Opponent captured pieces (what they captured from me - show my color pieces)
    local opponentCaptured = opponentColor == COLOR.WHITE and capturedByWhite or capturedByBlack
    local opponentAdvantage = board:CalculateMaterialAdvantage(opponentColor)
    if frame.opponentCapturedContainer then
        DeltaChess.UI:UpdateCapturedPieces(frame.opponentCapturedContainer, opponentCaptured,
            frame.opponentCapturedColor, opponentAdvantage > 0 and opponentAdvantage or nil)
    end
    
    -- Update time display per side: remaining clock if that side has a clock, else thinking time
    local currentTurn = board:GetCurrentTurn()
    if frame.playerClock then
        local myHasClock = (board:GetClock(myColor) or 0) > 0
        local myTime = myHasClock and board:TimeLeft(myColor) or board:TimeThinking(myColor)
        local myTurn = currentTurn == myColor
        local timeColor = myTurn and "|cFFFFFF00" or "|cFFFFFFFF"
        frame.playerClock:SetText(timeColor .. DeltaChess.UI:FormatTime(myTime or 0) .. "|r")
        frame.playerClock:Show()
    end
    if frame.opponentClock then
        local opponentHasClock = (board:GetClock(opponentColor) or 0) > 0
        local opponentTime = opponentHasClock and board:TimeLeft(opponentColor) or board:TimeThinking(opponentColor)
        local opponentTurn = currentTurn == opponentColor
        local timeColor = opponentTurn and "|cFFFFFF00" or "|cFFFFFFFF"
        frame.opponentClock:SetText(timeColor .. DeltaChess.UI:FormatTime(opponentTime or 0) .. "|r")
        frame.opponentClock:Show()
    end
    -- Refresh time every second while game is active (not when paused or ended)
    if board:IsActive() and not board:IsPaused() and frame:IsShown() then
        C_Timer.After(1, function()
            local board = DeltaChess.GetBoard(frame.gameId)
            DeltaChess.UI:UpdateBoard(frame)
        end)
    end
    
    -- Update move history in algebraic notation
    local historyStr = DeltaChess.UI:FormatMoveHistoryText(board:GetMoveHistory())
    
    if frame.historyInfo then
        -- One row per move with the time each side spent (also sizes the scroll child)
        DeltaChess.UI:RenderMoveList(frame.historyInfo, board:GetMoveHistory(), board:GetMoveDurations())
        -- Auto-scroll to bottom only when the move history text changed (new move added), not on every clock tick
        if frame.historyScroll then
            local lastStr = frame._lastHistoryStr
            if lastStr ~= historyStr then
                frame._lastHistoryStr = historyStr
                -- Defer scroll to next frame so layout/height is updated before we read scroll range
                C_Timer.After(0, function()
                    if frame.historyScroll and frame.historyScroll:GetParent() then
                        frame.historyScroll:SetVerticalScroll(frame.historyScroll:GetVerticalScrollRange())
                    end
                end)
            end
        end
    end
    
    -- Apply game-over UI state or re-enable buttons when game is active
    if board:IsEnded() then
        DeltaChess.UI:ApplyGameEndUIState(frame)
    else
        -- When a user action is pending (resign confirm or promotion), disable action buttons; otherwise re-enable
        local actionBlocked = (DeltaChess._actionBlocked or 0) > 0
        local currentTurn = board:GetCurrentTurn()
        local myColor = frame.myChessColor
        if actionBlocked then
            if frame.resignButton then frame.resignButton:Disable() end
            if frame.drawButton then frame.drawButton:Disable() end
            if frame.closeButton then frame.closeButton:Disable() end
        elseif board:IsPaused() then
            -- When paused, disable resign and draw but keep pause/unpause button active
            if frame.resignButton then frame.resignButton:Disable() end
            if frame.drawButton then frame.drawButton:Disable() end
        else
            local threefold = board:IsThreefoldRepetitionDrawPossible()
            if frame.resignButton then
                if isVsComputer and threefold then
                    frame.resignButton:SetText("Draw")
                    frame.resignButton:SetScript("OnClick", function()
                        local b = DeltaChess.GetBoard(frame.gameId)
                        if b and b:IsThreefoldRepetitionDrawPossible() then
                            b:EndGame()
                            DeltaChess.UI:ShowGameEnd(frame.gameId, frame)
                        end
                    end)
                else
                    frame.resignButton:SetText("Resign")
                    frame.resignButton:SetScript("OnClick", function()
                        local b = DeltaChess.GetBoard(frame.gameId)
                        if not b or not b:IsActive() then return end
                        DeltaChess._resignConfirmGameId = frame.gameId
                        DeltaChess.UI:ShowGamePopup(frame.gameId, "CHESS_RESIGN_CONFIRM", nil, frame.gameId)
                    end)
                end
                frame.resignButton:Enable()
            end
            if frame.drawButton then
                if isVsComputer then
                    frame.drawButton:SetText("Back")
                    frame.drawButton:SetScript("OnClick", function()
                        DeltaChess:TakeBackMove(frame.gameId)
                    end)
                    -- Back (takeback) only when it's the player's turn and there are moves to take back
                    local moveHistory = board:GetMoveHistory()
                    if currentTurn == myColor and #moveHistory > 0 then
                        frame.drawButton:Enable()
                    else
                        frame.drawButton:Disable()
                    end
                    if frame.drawButton.LockHighlight then frame.drawButton:UnlockHighlight() end
                else
                    frame.drawButton:SetText("Remis")
                    frame.drawButton:SetScript("OnClick", function()
                        DeltaChess:OfferDraw(frame.gameId)
                    end)
                    frame.drawButton:Enable()
                    if threefold then
                        if not frame.drawButton:GetHighlightTexture() then
                            frame.drawButton:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
                        end
                        if frame.drawButton.LockHighlight then frame.drawButton:LockHighlight() end
                    else
                        if frame.drawButton.UnlockHighlight then frame.drawButton:UnlockHighlight() end
                    end
                end
            end
        end
        if frame.closeButton and not actionBlocked then
            frame.closeButton:Enable()
            if isVsComputer then
                frame.closeButton:SetText("Pause")
                -- OnHide decides whether to pause now or after the computer moves.
                frame.closeButton:SetScript("OnClick", function()
                    frame:Hide()
                end)
            else
                if board:IsPaused() then
                    frame.closeButton:SetText("Unpause")
                    frame.closeButton:SetScript("OnClick", function()
                        DeltaChess:RequestUnpause(frame.gameId)
                    end)
                else
                    frame.closeButton:SetText("Pause")
                    frame.closeButton:SetScript("OnClick", function()
                        DeltaChess:RequestPause(frame.gameId)
                    end)
                end
            end
        end
    end
    
    -- Check for game end
    if board:IsEnded() then
        DeltaChess.UI:ShowGameEnd(frame.gameId, frame)
    end
end

-- Show/hide waiting overlay when waiting for ACK
function DeltaChess.UI:ShowWaitingOverlay(frame, show)
    if not frame then return end
    
    if show then
        local overlay = frame.waitingOverlay
        if overlay then
            if overlay.bg and not overlay.bg._colored then
                overlay.bg:SetColorTexture(0, 0, 0, 0.5)
                overlay.bg._colored = true
            end
            overlay:SetFrameLevel(frame:GetFrameLevel() + 10)
            overlay:Show()
        end
        
        -- Disable action buttons
        if frame.resignButton then
            frame.resignButton:Disable()
        end
        if frame.drawButton and not frame.isVsComputer then
            frame.drawButton:Disable()
        end
    else
        if frame.waitingOverlay then
            frame.waitingOverlay:Hide()
        end
        
        -- Re-enable action buttons only if game is still active
        local board = DeltaChess.GetBoard(frame.gameId)
        if board and board:IsActive() then
            if frame.resignButton then
                frame.resignButton:Enable()
            end
            if frame.drawButton and not frame.isVsComputer then
                frame.drawButton:Enable()
            end
        end
    end
end

-- Show promotion piece selection dialog
-- fromSquare, toSquare: UCI notation (e.g., "e7", "e8")
function DeltaChess.UI:ShowPromotionDialog(frame, fromSquare, toSquare, isVsComputer)
    -- Close existing promotion dialog
    if DeltaChess.frames.promotionDialog and DeltaChess.frames.promotionDialog:IsShown() then
        DeltaChess.frames.promotionDialog:Hide()
    end

    DeltaChess._actionBlocked = (DeltaChess._actionBlocked or 0) + 1
    if DeltaChess.UI.activeFrame then
        DeltaChess.UI:UpdateBoard(DeltaChess.UI.activeFrame)
    end

    local board = DeltaChess.GetBoard(frame.gameId)
    if not board then return end
    local playerColor = board:GetCurrentTurn()

    if not DeltaChess.frames.promotionDialog then
        local dialog = ChessPromotionDialog
        dialog:SetFrameStrata("FULLSCREEN_DIALOG")
        dialog:SetFrameLevel(350)
        dialog:SetMovable(false)
        dialog.TitleText:SetText("Promote pawn to:")
        for _, pieceType in ipairs({ "q", "r", "b", "n" }) do
            local btn = dialog["pieceBtn_" .. pieceType]
            btn.bg:SetColorTexture(0.85, 0.8, 0.7, 1)
            btn.texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            btn.highlight:SetColorTexture(1, 1, 1, 0.4)
            btn:SetHighlightTexture(btn.highlight)
        end
        DeltaChess.frames.promotionDialog = dialog
    end

    local dialog = DeltaChess.frames.promotionDialog
    
    -- Helper to clear all highlights
    local function clearHighlights()
        for sq, sqFrame in pairs(frame.squares) do
            if sqFrame.highlight then sqFrame.highlight:Hide() end
            if sqFrame.validMove then sqFrame.validMove:Hide() end
        end
    end
    
    -- Store move info for default promotion if closed without selecting (do not store board; get current via GetBoard in callback)
    dialog.pendingMove = {
        frame = frame,
        fromSquare = fromSquare,
        toSquare = toSquare,
        isVsComputer = isVsComputer
    }
    
    -- Default to queen if dialog is closed without selecting (e.g. via X button)
    dialog:SetScript("OnHide", function(self)
        DeltaChess._actionBlocked = math.max(0, (DeltaChess._actionBlocked or 0) - 1)
        if DeltaChess.UI.activeFrame then
            DeltaChess.UI:UpdateBoard(DeltaChess.UI.activeFrame)
        end
        local pm = self.pendingMove
        if pm and pm.frame.promotionPending then
            pm.frame.promotionPending = nil
            self.pendingMove = nil
            
            -- Clear selection
            pm.frame.selectedSquare = nil
            pm.frame.validMoves = {}
            for sq, sqFrame in pairs(pm.frame.squares) do
                if sqFrame.highlight then sqFrame.highlight:Hide() end
                if sqFrame.validMove then sqFrame.validMove:Hide() end
            end
            
            local board = DeltaChess.GetBoard(pm.frame.gameId)
            if not board then return end
            -- Default to queen promotion
            local uci = pm.fromSquare .. pm.toSquare .. "q"
            if pm.isVsComputer then
                DeltaChess.MakeMove(board, uci)
                
                -- Play sound for player's promotion move
                local lastMove = board:GetLastMove()
                local wasCapture = lastMove and lastMove:IsCapture()
                DeltaChess.Sound:PlayMoveSound(board, true, wasCapture, board)
                
                DeltaChess.UI:UpdateBoardAnimated(pm.frame, true)
                if DeltaChess.Minimap and DeltaChess.Minimap.UpdateYourTurnHighlight then
                    DeltaChess.Minimap:UpdateYourTurnHighlight()
                end
                if board:IsEnded() then
                    DeltaChess.UI:ShowGameEnd(pm.frame.gameId, pm.frame)
                    return
                end
                DeltaChess.AI:MakeMove(pm.frame.gameId, 500)
            else
                DeltaChess:SendMoveWithConfirmation(pm.frame.gameId, uci)
            end
        end
    end)
    
    -- Map piece types to UCI characters, and get proper texture character for player color
    local pieceTypes = {"q", "r", "b", "n"}

    for _, pieceType in ipairs(pieceTypes) do
        local btn = dialog["pieceBtn_" .. pieceType]
        local texChar = playerColor == COLOR.WHITE and pieceType:upper() or pieceType
        btn.texture:SetTexture(DeltaChess.UI:GetPieceTexture(texChar))
        btn:SetScript("OnClick", function()
            frame.promotionPending = nil
            dialog.pendingMove = nil  -- Clear so OnHide doesn't also make a move
            dialog:Hide()

            local board = DeltaChess.GetBoard(frame.gameId)
            if not board then return end
            -- Clear selection
            frame.selectedSquare = nil
            frame.validMoves = {}
            clearHighlights()

            -- Build UCI string with promotion
            local uci = fromSquare .. toSquare .. pieceType
            
            if isVsComputer then
                DeltaChess.MakeMove(board, uci)
                
                -- Play sound for player's promotion move
                local lastMove = board:GetLastMove()
                local wasCapture = lastMove and lastMove:IsCapture()
                DeltaChess.Sound:PlayMoveSound(board, true, wasCapture, board)
                
                DeltaChess.UI:UpdateBoardAnimated(frame, true)
                if DeltaChess.Minimap and DeltaChess.Minimap.UpdateYourTurnHighlight then
                    DeltaChess.Minimap:UpdateYourTurnHighlight()
                end
                if board:IsEnded() then
                    DeltaChess.UI:ShowGameEnd(frame.gameId, frame)
                    return
                end
                DeltaChess.AI:MakeMove(frame.gameId, 500)
            else
                DeltaChess:SendMoveWithConfirmation(frame.gameId, uci)
            end
        end)
    end

    dialog:Show()
end

-- Handle square click (uci is the UCI square notation like "e4")
-- Drag-and-drop for the interactive board. Click-to-move keeps working: dragging is
-- just "click the piece, then click the target" driven by mouse down/up.
local DRAG_THRESHOLD = 4

local function SquareUnderCursor(frame)
    for sq, sqFrame in pairs(frame.squares) do
        if sqFrame:IsVisible() and sqFrame:IsMouseOver() then return sq end
    end
end

local function GetMyBoardColor(frame, board)
    if board:OneOpponentIsEngine() then
        return board:GetPlayerColor()
    end
    return DeltaChess:GetMyColor(frame.gameId)
end

-- True if the piece on uci belongs to the local player (on either side's turn)
local function IsMyPiece(frame, uci)
    local board = DeltaChess.GetBoard(frame.gameId)
    if not board or board:IsEnded() then return false end
    local piece = DeltaChess.GetPieceAt(board, uci)
    local myColor = GetMyBoardColor(frame, board)
    return piece ~= nil and myColor ~= nil and DeltaChessFramework.Board.IsPieceColor(piece, myColor)
end

-- ==================== PRE-MOVES ====================
-- Queue is stored on the Board (per game). This UI only paints markers and
-- writes the queue on click/drag. Playing the queue is DeltaChess.SchedulePremove.

local PREMOVE_COLOR = { 0.25, 0.55, 1, 0.5 }

local function BoardOf(frame)
    return frame and DeltaChess.GetBoard(frame.gameId)
end

local function PremoveFrom(frame)
    local board = BoardOf(frame)
    return board and board:GetPremoveFrom()
end

local function HasPremove(frame)
    local board = BoardOf(frame)
    return board and (board:GetPremove() or board:GetPremoveFrom()) and true or false
end

function DeltaChess.UI:RefreshPremoveMarkers(frame)
    if not frame or not frame.squares then return end
    local board = BoardOf(frame)
    local pm = board and board:GetPremove()
    local from = board and board:GetPremoveFrom()
    local targets = {}
    if board and from then
        local myColor = GetMyBoardColor(frame, board)
        if myColor then
            for _, move in ipairs(DeltaChess.GetPremoveMovesAt(board, from, myColor)) do
                targets[move.square] = true
            end
        end
    end
    for sq, sqFrame in pairs(frame.squares) do
        local show = sq == from or (pm and (sq == pm.from or sq == pm.to))
        if show and not sqFrame.premoveMark then
            sqFrame.premoveMark = sqFrame:CreateTexture(nil, "OVERLAY")
            sqFrame.premoveMark:SetAllPoints()
            sqFrame.premoveMark:SetColorTexture(unpack(PREMOVE_COLOR))
        end
        if sqFrame.premoveMark then
            if show then sqFrame.premoveMark:Show() else sqFrame.premoveMark:Hide() end
        end
        local dot = targets[sq] and from ~= nil
        if dot and not sqFrame.premoveDot then
            sqFrame.premoveDot = sqFrame:CreateTexture(nil, "OVERLAY")
            sqFrame.premoveDot:SetSize(15, 15)
            sqFrame.premoveDot:SetPoint("CENTER")
            sqFrame.premoveDot:SetColorTexture(unpack(PREMOVE_COLOR))
        end
        if sqFrame.premoveDot then
            if dot then sqFrame.premoveDot:Show() else sqFrame.premoveDot:Hide() end
        end
    end
end

local function ClearPremove(frame)
    local board = BoardOf(frame)
    if board then board:ClearPremove() end
    DeltaChess.UI:RefreshPremoveMarkers(frame)
end

local function IsPremoveTarget(frame, uci)
    local board = BoardOf(frame)
    local from = board and board:GetPremoveFrom()
    if not board or not from then return false end
    local myColor = GetMyBoardColor(frame, board)
    if not myColor then return false end
    for _, move in ipairs(DeltaChess.GetPremoveMovesAt(board, from, myColor)) do
        if move.square == uci then return true end
    end
    return false
end

-- Handle a square click while it's the opponent's turn. Returns true if handled.
function DeltaChess.UI:HandlePremoveClick(frame, uci)
    local board = DeltaChess.GetBoard(frame.gameId)
    if not board or board:IsEnded() or board:IsPaused() then return false end
    local myColor = GetMyBoardColor(frame, board)
    if not myColor or board:GetCurrentTurn() == myColor then return false end
    if (DeltaChess._actionBlocked or 0) > 0 then return true end

    local mine = IsMyPiece(frame, uci)
    local from = board:GetPremoveFrom()
    if board:GetPremove() then
        ClearPremove(frame)
        if mine then board:SetPremoveFrom(uci) end
    elseif from and uci == from then
        ClearPremove(frame)
    elseif IsPremoveTarget(frame, uci) then
        board:SetPremove(from, uci)
    elseif mine then
        board:SetPremoveFrom(uci)
    else
        if from and DeltaChess.GetPieceAt(board, uci) then
            DeltaChess.Sound:PlayInvalidMove()
        end
        ClearPremove(frame)
    end
    self:RefreshPremoveMarkers(frame)
    return true
end

-- Called from UpdateBoard: paint markers and ask the game layer to play a queued move
function DeltaChess.UI:RefreshPremove(frame, board)
    if board:IsEnded() then
        if board.ClearPremove then board:ClearPremove() end
        self:RefreshPremoveMarkers(frame)
        return
    end
    self:RefreshPremoveMarkers(frame)
    local pm = board.GetPremove and board:GetPremove()
    local from = board.GetPremoveFrom and board:GetPremoveFrom()
    if not pm and not from then return end
    if board:GetCurrentTurn() ~= GetMyBoardColor(frame, board) then return end
    if pm then
        if DeltaChess.SchedulePremove then
            DeltaChess.SchedulePremove(frame.gameId)
        end
    else
        board:ClearPremove()
        self:RefreshPremoveMarkers(frame)
        if from and IsMyPiece(frame, from) then
            frame.selectedSquare = from
            frame.validMoves = DeltaChess.GetLegalMovesAt(board, from)
        end
    end
end

local function StopDrag(frame)
    local drag = frame._drag
    frame._drag = nil
    if frame._dragGhost then
        frame._dragGhost:SetScript("OnUpdate", nil)
        frame._dragGhost:Hide()
    end
    if drag and drag.texture then drag.texture:SetAlpha(1) end
    return drag
end

local function GetDragGhost(frame)
    local ghost = frame._dragGhost
    if not ghost then
        ghost = CreateFrame("Frame", nil, frame, "DeltaChessDragGhostTemplate")
        ghost:SetFrameStrata("TOOLTIP")
        ghost:EnableMouse(false)
        ghost:Hide()
        frame._dragGhost = ghost
    end
    return ghost
end

local function MoveGhostToCursor(ghost)
    local x, y = GetCursorPosition()
    local scale = ghost:GetEffectiveScale()
    ghost:ClearAllPoints()
    ghost:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale, y / scale)
end

-- Drop the dragged piece on the square under the cursor (if it's a legal move)
local function FinishDrag(frame)
    local drag = StopDrag(frame)
    if not drag or not drag.started then return end
    local target = SquareUnderCursor(frame)
    if target ~= drag.from then
        -- No click fires on the origin square when released elsewhere
        frame._dragSuppressClick = nil
    end
    if not target or target == drag.from then return end
    if PremoveFrom(frame) == drag.from then
        -- Opponent's turn: queue the drop as a pre-move
        if IsPremoveTarget(frame, target) then
            DeltaChess.UI:OnSquareClick(frame, target)
        else
            DeltaChess.Sound:PlayInvalidMove()
        end
        return
    end
    if frame.selectedSquare ~= drag.from then return end
    for _, move in ipairs(frame.validMoves or {}) do
        if move.square == target then
            DeltaChess.UI:OnSquareClick(frame, target)
            return
        end
    end
    -- Dropped on an illegal square: piece snaps back and stays selected
    DeltaChess.Sound:PlayInvalidMove()
end

function DeltaChess.UI:AttachSquareHandlers(frame)
    for uci, square in pairs(frame.squares) do
        square:SetScript("OnClick", function()
            if frame._dragSuppressClick == uci then
                frame._dragSuppressClick = nil
                return
            end
            DeltaChess.UI:OnSquareClick(frame, uci)
        end)

        square:SetScript("OnMouseDown", function(_, button)
            frame._dragSuppressClick = nil
            StopDrag(frame)
            if button == "RightButton" then
                if HasPremove(frame) then ClearPremove(frame) end
                return
            end
            if button ~= "LeftButton" or not IsMyPiece(frame, uci) then return end
            -- Own piece on a pre-move target: the click queues a recapture, don't pick it up
            if IsPremoveTarget(frame, uci) then return end
            if frame.selectedSquare ~= uci and PremoveFrom(frame) ~= uci then
                DeltaChess.UI:OnSquareClick(frame, uci)  -- selects, or picks a pre-move piece
            end
            if frame.selectedSquare ~= uci and PremoveFrom(frame) ~= uci then
                return  -- selection refused (paused, locked, ...)
            end
            frame._dragSuppressClick = uci

            local x, y = GetCursorPosition()
            local drag = { from = uci, x = x, y = y, texture = square.pieceTexture, started = false }
            frame._drag = drag
            local ghost = GetDragGhost(frame)
            ghost:SetScript("OnUpdate", function(self)
                if frame._drag ~= drag then
                    self:SetScript("OnUpdate", nil)
                    return
                end
                if not IsMouseButtonDown("LeftButton") then
                    FinishDrag(frame)  -- released before OnMouseUp reached us
                    return
                end
                if not drag.started then
                    local cx, cy = GetCursorPosition()
                    local s = UIParent:GetEffectiveScale()
                    if math.abs(cx - drag.x) / s < DRAG_THRESHOLD and math.abs(cy - drag.y) / s < DRAG_THRESHOLD then
                        return
                    end
                    drag.started = true
                    self:SetSize(drag.texture:GetWidth(), drag.texture:GetHeight())
                    self.tex:SetTexture(drag.texture:GetTexture())
                    drag.texture:SetAlpha(0.35)
                    self:Show()
                end
                MoveGhostToCursor(self)
            end)
            ghost.tex:SetTexture(nil)
            ghost:SetSize(1, 1)
            MoveGhostToCursor(ghost)
            ghost:Show()
        end)

        square:SetScript("OnMouseUp", function(_, button)
            if button == "LeftButton" then FinishDrag(frame) end
        end)
    end
end

function DeltaChess.UI:OnSquareClick(frame, uci)
    local board = DeltaChess.GetBoard(frame.gameId)
    if not board then return end
    local piece = DeltaChess.GetPieceAt(board, uci)
    local playerCharName, playerName = DeltaChess:GetLocalPlayerInfo()
    
    -- Block moves while a user action is pending (resign confirm or promotion dialog)
    if (DeltaChess._actionBlocked or 0) > 0 then
        return
    end

    -- Opponent's turn: clicks queue a pre-move instead
    if self:HandlePremoveClick(frame, uci) then
        return
    end

    -- Block moves while the game is paused
    if board:IsPaused() then
        DeltaChess:Print("Game is paused!")
        DeltaChess.Sound:PlayInvalidMove()
        return
    end
    
    -- Get game metadata
    local isVsComputer = board:OneOpponentIsEngine()
    local white = board:GetWhitePlayerName()
    local black = board:GetBlackPlayerName()
    local storedPlayerColor = board:GetPlayerColor()
    
    -- Check if board is locked (waiting for ACK)
    if not isVsComputer and DeltaChess:IsBoardLocked(frame.gameId) then
        DeltaChess:Print("Waiting for opponent to confirm previous move...")
        return
    end
    
    -- Check if it's player's turn
    local playerColor = nil
    if isVsComputer then
        -- In computer games, use stored player color
        playerColor = storedPlayerColor
    else
        -- In multiplayer, check by name
        if white == playerName then
            playerColor = COLOR.WHITE
        elseif black == playerName then
            playerColor = COLOR.BLACK
        end
    end
    
    local currentTurn = board:GetCurrentTurn()
    if not playerColor or currentTurn ~= playerColor then
        if isVsComputer then
            DeltaChess:Print("Wait for the computer to move!")
        else
            DeltaChess:Print("It's not your turn!")
        end
        DeltaChess.Sound:PlayInvalidMove()
        return
    end
    
    if board:IsEnded() then
        DeltaChess:Print("Game has ended!")
        DeltaChess.Sound:PlayInvalidMove()
        return
    end
    
    -- Helper to clear all highlights
    local function clearHighlights()
        for sq, sqFrame in pairs(frame.squares) do
            if sqFrame.highlight then sqFrame.highlight:Hide() end
            if sqFrame.validMove then sqFrame.validMove:Hide() end
        end
    end
    
    -- If no piece selected
    if not frame.selectedSquare then
        if piece and DeltaChessFramework.Board.IsPieceColor(piece, currentTurn) then
            -- Select piece
            frame.selectedSquare = uci
            frame.validMoves = DeltaChess.GetLegalMovesAt(board, uci)
            
            -- Highlight selected square
            frame.squares[uci].highlight:Show()
            
            -- Show valid moves
            for _, move in ipairs(frame.validMoves) do
                frame.squares[move.square].validMove:Show()
            end
        end
    else
        -- Check if clicking on valid move
        local clickedMove = nil
        for _, move in ipairs(frame.validMoves) do
            if move.square == uci then
                clickedMove = move
                break
            end
        end
        
        if clickedMove then
            local fromSquare = frame.selectedSquare
            local toSquare = uci  -- uci parameter is the clicked target square
            local moveUci = fromSquare .. toSquare  -- Build UCI string

            -- Promotion move: show piece selection first. A closed board (premove
            -- played after the window was hidden) promotes to queen, same as
            -- dismissing the dialog.
            if clickedMove.promotion then
                if frame:IsShown() then
                    frame.promotionPending = true
                    DeltaChess.UI:ShowPromotionDialog(frame, fromSquare, toSquare, isVsComputer)
                    return
                end
                moveUci = moveUci .. "q"
            end
            
            -- Handle based on game type
            if isVsComputer then
                -- Make the move immediately for computer games
                DeltaChess.MakeMove(board, moveUci)
                
                -- Play sound for player's move
                local lastMove = board:GetLastMove()
                local wasCapture = lastMove and lastMove:IsCapture()
                DeltaChess.Sound:PlayMoveSound(board, true, wasCapture, board)
                
                -- Clear selection
                frame.selectedSquare = nil
                frame.validMoves = {}

                DeltaChess.UI:UpdateBoardAnimated(frame, true)
                
                -- Update minimap (now computer's turn, icon should be yellow/waiting)
                if DeltaChess.Minimap and DeltaChess.Minimap.UpdateYourTurnHighlight then
                    DeltaChess.Minimap:UpdateYourTurnHighlight()
                end
                
                -- Check for game end
                if board:IsEnded() then
                    DeltaChess.UI:ShowGameEnd(frame.gameId, frame)
                    return
                end
                
                -- Trigger AI move
                DeltaChess.AI:MakeMove(frame.gameId, 500)
            else
                -- For multiplayer: send move first, apply after ACK
                -- Clear selection visually
                frame.selectedSquare = nil
                frame.validMoves = {}
                clearHighlights()
                
                -- Send move and wait for ACK (move will be applied when ACK received)
                DeltaChess:SendMoveWithConfirmation(frame.gameId, moveUci)
            end
            
        elseif piece and DeltaChessFramework.Board.IsPieceColor(piece, currentTurn) then
            -- Select different piece
            frame.selectedSquare = uci
            frame.validMoves = DeltaChess.GetLegalMovesAt(board, uci)
            
            -- Clear previous highlights
            clearHighlights()
            
            -- Highlight new selection
            frame.squares[uci].highlight:Show()
            
            -- Show valid moves
            for _, move in ipairs(frame.validMoves) do
                frame.squares[move.square].validMove:Show()
            end
        else
            -- Clicked on invalid square (not a valid move, not own piece)
            -- Play invalid move sound if clicking on opponent piece or occupied square
            if piece then
                DeltaChess.Sound:PlayInvalidMove()
            end
            
            -- Deselect
            frame.selectedSquare = nil
            frame.validMoves = {}
            
            -- Clear highlights
            clearHighlights()
        end
    end
end

-- Apply game-over UI state (clock stopped, buttons disabled). Idempotent; safe to call whenever game is ended.
-- Does not show dialog, play sound, or save to history.
function DeltaChess.UI:ApplyGameEndUIState(frame)
    if not frame or not frame.gameId then return end
    local board = DeltaChess.GetBoard(frame.gameId)
    if not board then return end
    if frame.clockTicker then
        frame.clockTicker:Cancel()
        frame.clockTicker = nil
    end
    if frame.resignButton then
        frame.resignButton:Disable()
    end
    if frame.drawButton then
        if frame.drawButton.UnlockHighlight then frame.drawButton:UnlockHighlight() end
        if board:OneOpponentIsEngine() and #board:GetMoveHistory() > 0 then
            frame.drawButton:Enable()
        else
            frame.drawButton:Disable()
        end
    end
    if frame.closeButton then
        frame.closeButton:Disable()
    end
end

--- Format a color-coded game title string: "|cFFRRGGBBWhite|r vs |cFFRRGGBBBlack|r".
-- Uses class colors for each player and shows engine name for computer games.
-- @param board Board object
-- @return string The formatted title (e.g. "|cFF00FF00PlayerA|r vs |cFFFF0000PlayerB|r")
function DeltaChess.UI:FormatGameTitle(board)
    if not board then return "" end

    local white = board:GetWhitePlayerName()
    local black = board:GetBlackPlayerName()
    local isVsComputer = board:OneOpponentIsEngine()
    local computerEngine = board:GetEngineId()

    -- Class colors
    local whiteR, whiteG, whiteB = DeltaChess.UI:GetPlayerColor(white or "?", board:GetWhitePlayerClass())
    local blackR, blackG, blackB = DeltaChess.UI:GetPlayerColor(black or "?", board:GetBlackPlayerClass())
    local whiteHex = string.format("|cFF%02X%02X%02X", whiteR * 255, whiteG * 255, whiteB * 255)
    local blackHex = string.format("|cFF%02X%02X%02X", blackR * 255, blackG * 255, blackB * 255)

    -- Display names: already BattleTags for BNet friends, character names with realm otherwise
    local whiteName = self:GetPlayerDisplayName(white)
    local blackName = self:GetPlayerDisplayName(black)

    if isVsComputer and computerEngine then
        local engine = DeltaChessFramework.Engines:Get(computerEngine)
        local engineName = engine and engine.name or computerEngine
        if whiteName == "Computer" then whiteName = "Computer (" .. engineName .. ")" end
        if blackName == "Computer" then blackName = "Computer (" .. engineName .. ")" end
    end

    if DeltaChess.AppendElo and DeltaChess.GetBoardSideElo then
        whiteName = DeltaChess:AppendElo(whiteName, DeltaChess:GetBoardSideElo(board, COLOR.WHITE))
        blackName = DeltaChess:AppendElo(blackName, DeltaChess:GetBoardSideElo(board, COLOR.BLACK))
    end

    return string.format("%s%s|r vs %s%s|r", whiteHex, whiteName, blackHex, blackName)
end

--- Show a game-related popup with the "Player1 vs Player2" title automatically added.
-- Builds the title from the board's white/black player names and delegates to StaticPopup_Show.
-- @param gameIdOrBoard string|Board  A game ID string or a Board object (useful when the board is already in history)
-- @param popupName string The StaticPopupDialogs key (e.g. "CHESS_GAME_END")
-- @param bodyText string|nil  Optional body text (maps to the second %s in the dialog template)
-- @param data any|nil     Optional data forwarded as the 4th arg to StaticPopup_Show
function DeltaChess.UI:ShowGamePopup(gameIdOrBoard, popupName, bodyText, data)
    local board
    if type(gameIdOrBoard) == "string" then
        board = DeltaChess.GetBoard(gameIdOrBoard)
    else
        board = gameIdOrBoard
    end
    local titleText = DeltaChess.UI:FormatGameTitle(board)
    StaticPopup_Show(popupName, titleText, bodyText, data)
end

-- Show game end screen (dialog, sound, save to history). Can be called with or without a board frame.
-- @param gameId string The game ID
-- @param frame table|nil Optional board frame (if open)
function DeltaChess.UI:ShowGameEnd(gameId, frame)
    -- Apply frame UI state if a frame is provided
    if frame then
        self:ApplyGameEndUIState(frame)
    end
    
    local board = DeltaChess.GetBoard(gameId)
    if not board then return end
    
    -- Guard against showing the dialog more than once per game (stored on the board)
    if board:GetGameMeta("_gameEndShown") then return end
    board:SetGameMeta("_gameEndShown", true)
    
    -- Also mark the frame so legacy checks still work
    if frame then
        frame.gameEndShown = true
    end
    
    -- Get game metadata
    local white = board:GetWhitePlayerName()
    local black = board:GetBlackPlayerName()
    local resignedPlayer = board:GetResignedPlayer()

    local resultText = ""

    local reason = board:GetEndReason()
    local result = board:GetResult()
    
    local winnerName = result == Constants.WHITE and white or (result == Constants.BLACK and black or nil)
    local loserName = result == Constants.WHITE and black or (result == Constants.BLACK and white or nil)
    
    if reason == Constants.REASON_CHECKMATE then
        resultText = (winnerName or "Someone") .. " wins by checkmate!"
    elseif reason == Constants.REASON_STALEMATE then
        resultText = "Remis by stalemate!"
    elseif reason == Constants.REASON_FIFTY_MOVE then
        resultText = "Remis!"
    elseif reason == Constants.REASON_REMIS then
        resultText = "Remis by agreement!"
    elseif reason == Constants.REASON_RESIGNATION or resignedPlayer then
        resultText = (resignedPlayer or loserName or "Someone") .. " resigned. " .. 
                     (resignedPlayer and ((resignedPlayer == white) and black or white) or winnerName or "Someone") .. " wins!"
    elseif reason == Constants.REASON_TIMEOUT then
        resultText = (loserName or "Someone") .. " ran out of time. " .. (winnerName or "Someone") .. " wins!"
    end
    
    -- Play game end sound
    DeltaChess.Sound:PlayGameEndSound(board)
    
    -- Save the game to history (only if still in active games) — use current board instance
    local boardToSave = DeltaChess.GetBoard(gameId)
    if boardToSave then
        boardToSave:SetEndTime(DeltaChessFramework.Util.TimeNow())
        DeltaChess:SaveGameToHistory(boardToSave)
    end

    DeltaChess.UI:ShowGamePopup(board, "CHESS_GAME_END", resultText)
end

-- Game end popup
StaticPopupDialogs["CHESS_GAME_END"] = {
    text = "%s\n\n%s",
    button1 = "OK",
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
    OnShow = function(dialog)
        -- Ensure popup appears above the board and PGN window
        dialog:SetFrameStrata("FULLSCREEN_DIALOG")
        dialog:SetFrameLevel(350)
    end,
}

-- Draw offer popup
StaticPopupDialogs["CHESS_DRAW_OFFER"] = {
    text = "%s\n\nYour opponent offers a remis. Do you accept?",
    button1 = "Accept",
    button2 = "Decline",
    OnAccept = function(self, gameId)
        DeltaChess:AcceptDraw(gameId)
    end,
    OnCancel = function(self, gameId)
        DeltaChess:DeclineDraw(gameId)
    end,
    OnShow = function(dialog)
        -- Ensure popup appears above the board
        dialog:SetFrameStrata("FULLSCREEN_DIALOG")
        dialog:SetFrameLevel(350)
    end,
    timeout = 30,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}
