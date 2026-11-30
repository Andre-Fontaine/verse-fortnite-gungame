using { /Verse.org/Verse }

# --- LOCALIZED MESSAGES ---
LobbyWaitingText<localizes>(Current : int, Required : int) : message = "Waiting for players: {Current} / {Required}"
LobbyCountdownText<localizes>(Seconds : int) : message = "Next round starts in {Seconds}s"
RoomStatusText<localizes>(Kills : int, Target : int) : message = "Kills: {Kills} / {Target}"
QualifiedWaitingText<localizes>() : message = "QUALIFIED! Waiting for room to finish..."
QualificationBannerText<localizes>() : message = "QUALIFIED! Moving to Next Room!"
ShowdownCountdownText<localizes>(Seconds : int) : message = "FINAL SHOWDOWN   |   Starts in {Seconds}s"
CountdownText<localizes>(Seconds : int) : message = "Round starts in: {Seconds}..."
VictoryText<localizes>() : message = "MATCH OVER! Returning to lobby..."
QualificationRaceText<localizes>(Kills : int, Target : int, Spots : int, Seconds : int) : message = "Kills {Kills}/{Target}   |   Spots left {Spots}   |   {Seconds}s"
SuddenDeathText<localizes>(Seconds : int) : message = "SUDDEN DEATH   |   Next kill qualifies   |   {Seconds}s"
SuddenDeathWaitingText<localizes>(Seconds : int) : message = "SUDDEN DEATH   |   Tied leaders only   |   {Seconds}s"
