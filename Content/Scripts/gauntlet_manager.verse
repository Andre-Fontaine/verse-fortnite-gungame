using { /UnrealEngine.com/Temporary/Diagnostics }
using { /UnrealEngine.com/Temporary/SpatialMath }
using { /UnrealEngine.com/Temporary/UI }
using { /Fortnite.com/Devices }
using { /Fortnite.com/Characters }
using { /Fortnite.com/FortPlayerUtilities }
using { /Fortnite.com/Game }
using { /Verse.org/Simulation }
using { /Verse.org/Random }
using { /Verse.org/Verse }

gauntlet_manager := class(creative_device):

    # ==========================================
    # UEFN EDITABLE PROPERTIES
    # ==========================================

    @editable
    LobbyRequiredPlayers : int = 10

    @editable
    LobbyCountdownSeconds : int = 10

    # Below this many active players, kills stop counting and the Final Showdown starts.
    @editable
    MinPlayersForRooms : int = 5

    # Starts with one player and enables guard opponents for practice.
    @editable
    SoloTestMode : logic = false

    @editable
    RoomKillRequirements : []int = array{5, 3, 2, 1, 1}

    @editable
    RoomTimeLimitSeconds : float = 60.0

    @editable
    SuddenDeathSeconds : float = 15.0

    # World-space offsets from the last room teleporter.
    @editable
    ShowdownSpawnOffsets : []vector3 = array:
        vector3{X := -1650.0, Y := -950.0}
        vector3{X := 1300.0, Y := -650.0}
        vector3{X := -550.0, Y := 740.0}
        vector3{X := 250.0, Y := -2270.0}
        vector3{X := -1700.0, Y := 390.0}
        vector3{X := 1500.0, Y := -1600.0}
        vector3{X := -1450.0, Y := -1790.0}
        vector3{X := 1150.0, Y := 650.0}

    # --- LOBBY DEVICES ---
    @editable
    LobbyTeleporter : teleporter_device = teleporter_device{}

    @editable
    LobbyHUD : hud_message_device = hud_message_device{}

    # --- ROOM DEVICES ---
    @editable
    RoomTeleporters : []teleporter_device = array{}

    @editable
    RoomHUDMessages : []hud_message_device = array{}

    @editable
    QualificationHUD : hud_message_device = hud_message_device{}

    # --- RANDOMIZED WEAPON POOLS ---
    @editable
    Room1GranterPool : []item_granter_device = array{}

    @editable
    Room2GranterPool : []item_granter_device = array{}

    @editable
    Room3GranterPool : []item_granter_device = array{}

    @editable
    Room4GranterPool : []item_granter_device = array{}

    @editable
    Room5GranterPool : []item_granter_device = array{}



    # Guard spawners are used only in SoloTestMode.
    @editable
    Room1Spawners : []guard_spawner_device = array{}

    @editable
    Room2Spawners : []guard_spawner_device = array{}

    @editable
    Room3Spawners : []guard_spawner_device = array{}

    @editable
    Room4Spawners : []guard_spawner_device = array{}

    @editable
    Room5Spawners : []guard_spawner_device = array{}

    # --- UTILITY DEVICES ---
    @editable
    WeaponStripper : item_remover_device = item_remover_device{}


    @editable
    SpectatorTeleporter : teleporter_device = teleporter_device{}

    @editable
    SpectatorGranter : item_granter_device = item_granter_device{}

    # ==========================================
    # GAME STATE TRACKING
    # ==========================================

    var PlayerCurrentRoom : [agent]int = map{}
    var PlayerKillsInCurrentRoom : [agent]int = map{}
    var PlayerIsQualified : [agent]logic = map{}
    var RoomTargetQuota : [int]int = map{}
    var ActiveRoomGranterIndices : [int]int = map{}

    var InLobby : [agent]logic = map{}
    var IsGauntletSpectator : [agent]logic = map{}
    var ActiveGamePlayers : [agent]logic = map{}

    var SubscribedCharacters : [agent]fort_character = map{}
    var KillOrder : [agent]int = map{}
    var NextKillOrder : int = 0
    var RoomSequence : int = 0
    var RoomScoringOpen : logic = false
    var RoomDeadline : float = 0.0
    var SuddenDeathKills : int = -1
    var ShowdownArrived : [agent]logic = map{}
    var RoomStatusWidgets : [player]room_status_widget = map{}
    var ActivePracticeRoom : int = -1
    var VictoryInProgress : logic = false

    var LobbyPlayerCount : int = 0
    var LobbySequenceStarted : logic = false
    var LobbyCountdownId : int = 0
    var LobbyCountdownRemaining : int = 0
    var RoundInProgress : logic = false
    var IsFinalShowdownActive : logic = false


    # ==========================================
    # LIFECYCLE & LOBBY MANAGEMENT
    # ==========================================

    OnBegin<override>()<suspends> : void =
        Print("Gauntlet Manager OnBegin started.")
        GetPlayspace().PlayerAddedEvent().Subscribe(OnPlayerAdded)

        GetPlayspace().PlayerRemovedEvent().Subscribe(OnPlayerRemoved)

        for (RoomSpawners : GetGuardSpawnerGroups()):
            for (Spawner : RoomSpawners):
                Spawner.EliminatedEvent.Subscribe(OnPracticeGuardEliminated)
        SetPracticeRoom(-1)

        for (Agent : GetPlayspace().GetPlayers()):
            InitializePlayerInLobby(Agent)

    OnPlayerAdded(Agent : agent) : void =
        InitializePlayerInLobby(Agent)

    InitializePlayerInLobby(Agent : agent) : void =
        if (IsInLobby(Agent) = true) { return }
        if (IsActiveInGame(Agent) = true) { return }
        if (IsGauntletSpectator[Agent] = true) { return }



        if (RoundInProgress = true):
            MakePlayerSpectator(Agent)
            return

        if (set InLobby[Agent] = true, set PlayerCurrentRoom[Agent] = 0, set PlayerKillsInCurrentRoom[Agent] = 0, set PlayerIsQualified[Agent] = false, set ActiveGamePlayers[Agent] = false, set IsGauntletSpectator[Agent] = false):
            set LobbyPlayerCount += 1
            RefreshLobbyHUD()
            spawn{ TeleportAgentToLobby(Agent) }

            RequiredPlayers := GetRequiredLobbyPlayers()
            Print("Participant registered in lobby. Total: {LobbyPlayerCount}/{RequiredPlayers}")

            if (LobbyPlayerCount >= RequiredPlayers and LobbySequenceStarted = false):
                set LobbySequenceStarted = true
                set LobbyCountdownId += 1
                set LobbyCountdownRemaining = if (LobbyCountdownSeconds > 0) then LobbyCountdownSeconds else 1
                RefreshLobbyHUD()
                spawn{ RunLobbyCountdown(LobbyCountdownId) }

    RunLobbyCountdown(CountdownId : int)<suspends> : void =
        loop:
            Sleep(1.0)
            if (LobbyCountdownId <> CountdownId or RoundInProgress = true) { return }
            set LobbyCountdownRemaining -= 1
            if (LobbyCountdownRemaining <= 0):
                ExecuteStartGameRound()
                return
            RefreshLobbyHUD()

    ExecuteStartGameRound()<suspends> : void =
        Print("Executing Start Game Round... Transitioning players to Room 1.")
        set RoundInProgress = true
        set IsFinalShowdownActive = false
        SelectRandomWeaponsForMatch()

        var StartingPlayerCount : int = 0

        if (RoomTeleporters.Length > 0, Room1Teleporter := RoomTeleporters[0]):
            for (Agent : GetPlayspace().GetPlayers()):
                if (IsGauntletSpectator[Agent] = false):
                    LobbyHUD.Hide(Agent)

                    if (set InLobby[Agent] = false, set PlayerCurrentRoom[Agent] = 0, set PlayerKillsInCurrentRoom[Agent] = 0, set PlayerIsQualified[Agent] = false, set ActiveGamePlayers[Agent] = true):
                        set StartingPlayerCount += 1
                        WeaponStripper.Remove(Agent)

                        spawn{ TeleportAgentToRoom(Agent, Room1Teleporter, 0) }

        CalculateAndSetRoomQuota(0, StartingPlayerCount)

        Sleep(0.5)
        spawn{ StartRoomCountdown(0) }


    # ==========================================
    # TELEPORTATION & RESPAWN
    # ==========================================

    TeleportAgentToLobby(Agent : agent)<suspends> : void =
        LobbyTransform := LobbyTeleporter.GetTransform()
        Deadline := GetSimulationElapsedTime() + 2.0
        var RespawnRequested : logic = false
        loop:
            if (IsInLobby(Agent) = false) { return }
            if (FC := Agent.GetFortCharacter[], FC.IsActive[]):
                if (FC.TeleportTo[LobbyTransform.Translation, LobbyTransform.Rotation]):
                    SubscribeToEliminations(Agent, FC)
                    FC.SetVulnerability(true)
                    break
            else if (RespawnRequested = false, GetSimulationElapsedTime() >= Deadline):
                set RespawnRequested = true
                Agent.Respawn(LobbyTransform.Translation, LobbyTransform.Rotation)
            Sleep(0.2)

    TeleportAgentToRoom(Agent : agent, TargetTeleporter : teleporter_device, RoomIndex : int)<suspends> : void =
        TargetTransform := TargetTeleporter.GetTransform()
        loop:
            if (IsActiveInGame(Agent) = false) { return }
            if (CurrentRoom := PlayerCurrentRoom[Agent], CurrentRoom <> RoomIndex) { return }
            if (FC := Agent.GetFortCharacter[]):
                OffsetX := GetRandomFloat(-150.0, 150.0)
                OffsetY := GetRandomFloat(-150.0, 150.0)
                TargetPos := TargetTransform.Translation + vector3{X := OffsetX, Y := OffsetY, Z := 10.0}

                if (FC.IsActive[], FC.TeleportTo[TargetPos, TargetTransform.Rotation]):
                    SubscribeToEliminations(Agent, FC)
                    Print("Teleported player to Room {RoomIndex + 1}.")
                    break
            Sleep(0.2)

    SubscribeToEliminations(Agent : agent, Character : fort_character) : void =
        if (Previous := SubscribedCharacters[Agent], Previous = Character) { return }
        if (set SubscribedCharacters[Agent] = Character):
            Character.EliminatedEvent().Subscribe(OnPlayerEliminated)

    HandlePlayerRespawn(Agent : agent)<suspends> : void =
        Deadline := GetSimulationElapsedTime() + 2.0
        var RespawnRequested : logic = false
        loop:
            if (IsActiveInGame(Agent) = false or RoundInProgress = false or IsFinalShowdownActive = true):
                return
            if (FC := Agent.GetFortCharacter[], FC.IsActive[], RoomIndex := PlayerCurrentRoom[Agent], Target := RoomTeleporters[RoomIndex]):
                WeaponStripper.Remove(Agent)
                TeleportAgentToRoom(Agent, Target, RoomIndex)
                if (IsQualified(Agent) = false, RoomScoringOpen = true, PlayerCurrentRoom[Agent] = RoomIndex):
                    GrantWeaponForRoom(Agent, RoomIndex)
                return
            else if (RespawnRequested = false, GetSimulationElapsedTime() >= Deadline, RoomIndex := PlayerCurrentRoom[Agent], Target := RoomTeleporters[RoomIndex]):
                set RespawnRequested = true
                Transform := Target.GetTransform()
                Agent.Respawn(Transform.Translation, Transform.Rotation)
            Sleep(0.2)

    AdvancePlayerToNextRoomEarly(Agent : agent, CurrentRoomIndex : int) : void =
        NextRoomIndex := CurrentRoomIndex + 1
        if (set PlayerCurrentRoom[Agent] = NextRoomIndex, set PlayerKillsInCurrentRoom[Agent] = 0):
            WeaponStripper.Remove(Agent)

            QualificationHUD.SetText(QualificationBannerText())
            QualificationHUD.Show(Agent)

            if (NextRoomIndex < RoomTeleporters.Length - 1, TargetTeleporter := RoomTeleporters[NextRoomIndex]):
                spawn{ TeleportAgentToRoom(Agent, TargetTeleporter, NextRoomIndex) }

                if (NextRoomIndex < RoomHUDMessages.Length, NextHUD := RoomHUDMessages[NextRoomIndex]):
                    if (IsFinalShowdownActive = false):
                        NextHUD.SetText(QualifiedWaitingText())
                        NextHUD.Show(Agent)

    # ==========================================
    # PROGRESSION, QUOTAS & COMBAT LOGIC
    # ==========================================

    SelectRandomWeaponsForMatch() : void =
        Pools := array{Room1GranterPool, Room2GranterPool, Room3GranterPool, Room4GranterPool, Room5GranterPool}
        for (RoomIdx -> Pool : Pools):
            if (Pool.Length > 0):
                RandomIndex := GetRandomInt(0, Pool.Length - 1)
                if (set ActiveRoomGranterIndices[RoomIdx] = RandomIndex):
                    Print("Selected Room {RoomIdx + 1} Weapon Index: {RandomIndex}")

    CalculateAndSetRoomQuota(RoomIndex : int, TotalPlayersInRoom : int) : void =
        var Quota : int = 1
        if (TotalPlayersInRoom = 2):
            set Quota = 2
        else if (CalculatedQuota := Quotient[TotalPlayersInRoom * 3, 4], CalculatedQuota > 0):
            set Quota = CalculatedQuota

        if (set RoomTargetQuota[RoomIndex] = Quota):
            Print("Room {RoomIndex + 1} Target Survivor Quota: {Quota} (from {TotalPlayersInRoom} participants)")

    OnPlayerRemoved(Player : player) : void =
        RemoveRoomStatus(Player)
        if (set IsGauntletSpectator[Player] = false) {}
        if (IsInLobby(Player) = true):
            if (set InLobby[Player] = false):
                set LobbyPlayerCount -= 1
                RequiredPlayers := GetRequiredLobbyPlayers()
                if (LobbyPlayerCount < RequiredPlayers, LobbySequenceStarted = true):
                    set LobbySequenceStarted = false
                    set LobbyCountdownId += 1
                    set LobbyCountdownRemaining = 0
                RefreshLobbyHUD()

        if (IsActiveInGame(Player) = true):
            if (set ActiveGamePlayers[Player] = false):
                if (IsFinalShowdownActive = true):
                    CheckRoundEndCondition()
                else if (RoomScoringOpen = true, RoomIndex := PlayerCurrentRoom[Player]):
                    if (IsQualified(Player) = true):
                        CloseRoomIfReady(RoomIndex - 1)
                    else:
                        CloseRoomIfReady(RoomIndex)
                if (CheckRemainingActivePlayersCount() = 0 and RoundInProgress = true):
                    ResetMatchToLobby()

    OnPlayerEliminated(Result : elimination_result) : void =
        if (Spectator := Result.EliminatedCharacter.GetAgent[], IsGauntletSpectator[Spectator] = true):
            spawn{ MovePlayerToSpectatorArea(Spectator) }
            return

        if (Victim := Result.EliminatedCharacter.GetAgent[], IsActiveInGame(Victim) = true, VictoryInProgress = false):
            if (IsFinalShowdownActive = true):
                if (set ActiveGamePlayers[Victim] = false):
                    MakePlayerSpectator(Victim)
                    CheckRoundEndCondition()
            else:
                if (RoomScoringOpen = true, VictimRoom := PlayerCurrentRoom[Victim], IsQualified(Victim) = false):
                    if:
                        Eliminator := Result.EliminatingCharacter?
                        Killer := Eliminator.GetAgent[]
                        Killer <> Victim
                        IsActiveInGame(Killer) = true
                        IsQualified(Killer) = false
                        PlayerCurrentRoom[Killer] = VictimRoom
                    then:
                        OnPlayerScoredKill(Killer, VictimRoom)
                if (IsActiveInGame(Victim) = true, IsFinalShowdownActive = false):
                    spawn{ HandlePlayerRespawn(Victim) }

    GetGuardSpawnerGroups()<transacts> : [][]guard_spawner_device =
        array{Room1Spawners, Room2Spawners, Room3Spawners, Room4Spawners, Room5Spawners}

    SetPracticeRoom(RoomIndex : int) : void =
        set ActivePracticeRoom = -1
        for (RoomSpawners : GetGuardSpawnerGroups()):
            for (Spawner : RoomSpawners):
                Spawner.Disable()
                Spawner.Despawn()

        if (SoloTestMode = true, RoomSpawners := GetGuardSpawnerGroups()[RoomIndex]):
            set ActivePracticeRoom = RoomIndex
            Print("Room {RoomIndex + 1} practice wave: enabling {RoomSpawners.Length} guard spawners.")
            for (Spawner : RoomSpawners):
                Spawner.Reset()
                Spawner.Enable()

    OnPracticeGuardEliminated(Result : device_ai_interaction_result) : void =
        if:
            SoloTestMode = true
            ActivePracticeRoom >= 0
            VictoryInProgress = false
            Killer := Result.Source?
            IsActiveInGame(Killer) = true
            IsQualified(Killer) = false
            PlayerCurrentRoom[Killer] = ActivePracticeRoom
        then:
            if (IsFinalShowdownActive = true):
                Kills := GetPlayerKills(Killer) + 1
                if (set PlayerKillsInCurrentRoom[Killer] = Kills):
                    if (Kills >= GetKillsRequiredForRoom(ActivePracticeRoom)):
                        SetPracticeRoom(-1)
                        HandleVictory(Killer)
                    else:
                        UpdateRoomHUD(Killer, ActivePracticeRoom, Kills)
            else if (RoomScoringOpen = true):
                OnPlayerScoredKill(Killer, ActivePracticeRoom)

    OnPlayerScoredKill(Killer : agent, RoomIndex : int) : void =
        RequiredKills := GetKillsRequiredForRoom(RoomIndex)
        CurrentKills := GetPlayerKills(Killer) + 1
        if (SuddenDeathKills >= 0, CurrentKills - 1 <> SuddenDeathKills) { return }
        set NextKillOrder += 1
        if (set PlayerKillsInCurrentRoom[Killer] = CurrentKills, set KillOrder[Killer] = NextKillOrder):
            if (SuddenDeathKills >= 0 or CurrentKills >= RequiredKills):
                MarkPlayerQualified(Killer, RoomIndex)
                CloseRoomIfReady(RoomIndex)
            if (RoomScoringOpen = true):
                RefreshRoomHUD(RoomIndex)

    MarkPlayerQualified(Agent : agent, RoomIndex : int) : void =
        if (set PlayerIsQualified[Agent] = true):
            HideRoomStatus(Agent)
            if (HUD := RoomHUDMessages[RoomIndex]):
                HUD.Hide(Agent)
            AdvancePlayerToNextRoomEarly(Agent, RoomIndex)

    CloseRoomIfReady(RoomIndex : int) : void =
        if (GetPlayersInRoomCount(RoomIndex + 1) >= GetTargetQuota(RoomIndex) or GetPlayersInRoomCount(RoomIndex) = 0):
            CompleteRoomWaveAndTransition(RoomIndex)

    RefreshRoomHUD(RoomIndex : int) : void =
        for (Player : GetPlayspace().GetPlayers()):
            if (IsActiveInGame(Player) = true, PlayerCurrentRoom[Player] = RoomIndex, IsQualified(Player) = false):
                UpdateRoomHUD(Player, RoomIndex, GetPlayerKills(Player))

    CountDownRoom(RoomIndex : int, Sequence : int)<suspends> : void =
        loop:
            if (RoomSequence <> Sequence or RoomScoringOpen = false) { return }
            Remaining := RoomDeadline - GetSimulationElapsedTime()
            if (Remaining <= 0.0) { return }
            RefreshRoomHUD(RoomIndex)
            Sleep(if (Remaining < 1.0) then Remaining else 1.0)

    GetSuddenDeathCutoff(RoomIndex : int) : int =
        Spots := GetTargetQuota(RoomIndex) - GetPlayersInRoomCount(RoomIndex + 1)
        if (Spots <> 1 or SoloTestMode = true or SuddenDeathSeconds <= 0.0) { return -1 }

        var HighestKills : int = -1
        var TiedPlayers : int = 0
        for (Player : GetPlayspace().GetPlayers()):
            if (IsActiveInGame(Player) = true, PlayerCurrentRoom[Player] = RoomIndex):
                Kills := GetPlayerKills(Player)
                if (Kills > HighestKills):
                    set HighestKills = Kills
                    set TiedPlayers = 1
                else if (Kills = HighestKills):
                    set TiedPlayers += 1
        return if (TiedPlayers > 1) then HighestKills else -1

    RunRoomTimer(RoomIndex : int, Sequence : int)<suspends> : void =
        CountDownRoom(RoomIndex, Sequence)
        if (RoomSequence <> Sequence or RoomScoringOpen = false) { return }

        set SuddenDeathKills = GetSuddenDeathCutoff(RoomIndex)
        if (SuddenDeathKills >= 0):
            set RoomDeadline = GetSimulationElapsedTime() + SuddenDeathSeconds
            CountDownRoom(RoomIndex, Sequence)
            if (RoomSequence <> Sequence or RoomScoringOpen = false) { return }

        FillOpenQualificationSpots(RoomIndex)

    FillOpenQualificationSpots(RoomIndex : int) : void =
        var OpenSpots : int = GetTargetQuota(RoomIndex) - GetPlayersInRoomCount(RoomIndex + 1)
        loop:
            if (OpenSpots <= 0) { break }
            var BestPlayer : ?agent = false
            var BestKills : int = -1
            var BestOrder : int = 0
            for (Player : GetPlayspace().GetPlayers()):
                if (IsActiveInGame(Player) = true, PlayerCurrentRoom[Player] = RoomIndex):
                    Kills := GetPlayerKills(Player)
                    Order := if (RecordedOrder := KillOrder[Player]) then RecordedOrder else 0
                    if (Kills > BestKills or (Kills = BestKills and Order < BestOrder)):
                        set BestPlayer = option{Player}
                        set BestKills = Kills
                        set BestOrder = Order
            if (Player := BestPlayer?):
                MarkPlayerQualified(Player, RoomIndex)
                set OpenSpots -= 1
            else:
                break
        CompleteRoomWaveAndTransition(RoomIndex)

    CompleteRoomWaveAndTransition(RoomIndex : int) : void =
        set RoomScoringOpen = false
        set SuddenDeathKills = -1
        SetPracticeRoom(-1)
        NextRoomIndex := RoomIndex + 1

        if (RoomIndex < RoomHUDMessages.Length, HUD := RoomHUDMessages[RoomIndex]):
            HUD.Hide()

        for (Agent : GetPlayspace().GetPlayers()):
            if (PlayerRoom := PlayerCurrentRoom[Agent], PlayerRoom = RoomIndex, IsActiveInGame(Agent) = true):
                if (IsQualified(Agent) = false):
                    if (set ActiveGamePlayers[Agent] = false):
                        MakePlayerSpectator(Agent)

        var SurvivingCount : int = 0
        for (Agent : GetPlayspace().GetPlayers()):
            if (PlayerRoom := PlayerCurrentRoom[Agent], PlayerRoom = NextRoomIndex, IsActiveInGame(Agent) = true):
                set SurvivingCount += 1

        if (SurvivingCount = 0):
            ResetMatchToLobby()
        else if ((SoloTestMode = false and SurvivingCount < MinPlayersForRooms) or NextRoomIndex >= RoomTeleporters.Length - 1):
            set IsFinalShowdownActive = true
            FinalIndex := RoomTeleporters.Length - 1
            if (FinalTeleporter := RoomTeleporters[FinalIndex]):
                var SpawnSlot : int = 0
                for (Agent : GetPlayspace().GetPlayers()):
                    if (IsActiveInGame(Agent) = true):
                        if (set PlayerCurrentRoom[Agent] = FinalIndex, set PlayerKillsInCurrentRoom[Agent] = 0):
                            WeaponStripper.Remove(Agent)
                            spawn{ PlaceShowdownPlayer(Agent, FinalTeleporter, SpawnSlot) }
                            set SpawnSlot += 1
                    else if (IsGauntletSpectator[Agent] = true):
                        WeaponStripper.Remove(Agent)

                spawn{ StartFinalShowdownSequence(FinalIndex) }

        else:
            set KillOrder = map{}
            set NextKillOrder = 0
            CalculateAndSetRoomQuota(NextRoomIndex, SurvivingCount)
            spawn{ StartRoomCountdown(NextRoomIndex) }

    PlaceShowdownPlayer(Agent : agent, Teleporter : teleporter_device, Slot : int)<suspends> : void =
        Target := Teleporter.GetTransform()
        Offset := if (Index := Mod[Slot, ShowdownSpawnOffsets.Length], SpawnOffset := ShowdownSpawnOffsets[Index]) then SpawnOffset else vector3{}
        Position := Target.Translation + Offset
        TowardCenter := vector3{X := -168.0, Y := -671.0} - Offset
        Facing := MakeRotationFromYawPitchRollDegrees(ArcTan(TowardCenter.Y, TowardCenter.X) * 180.0 / PiFloat, 0.0, 0.0)
        Deadline := GetSimulationElapsedTime() + 2.0
        var RespawnRequested : logic = false
        loop:
            if (IsFinalShowdownActive = false or IsActiveInGame(Agent) = false or VictoryInProgress = true) { return }
            if (Character := Agent.GetFortCharacter[], Character.IsActive[]):
                if (Character.TeleportTo[Position, Facing]):
                    SubscribeToEliminations(Agent, Character)
                    if (set ShowdownArrived[Agent] = true):
                        Character.SetVulnerability(RoomScoringOpen)
                        if (RoomScoringOpen = true):
                            GrantWeaponForRoom(Agent, RoomTeleporters.Length - 1)
                    return
            else if (RespawnRequested = false, GetSimulationElapsedTime() >= Deadline):
                set RespawnRequested = true
                Agent.Respawn(Position, Facing)
            Sleep(0.2)

    StartFinalShowdownSequence(FinalIndex : int)<suspends> : void =
        for (I := 0 .. RoomHUDMessages.Length - 1):
            if (HUD := RoomHUDMessages[I]) { HUD.Hide() }

        ReadyDeadline := GetSimulationElapsedTime() + 4.0
        loop:
            if (IsFinalShowdownActive = false or VictoryInProgress = true) { return }
            var WaitingForPlayer : logic = false
            for (Player : GetPlayspace().GetPlayers()):
                if (IsActiveInGame(Player) = true, not (ShowdownArrived[Player] = true)):
                    set WaitingForPlayer = true
            if (WaitingForPlayer = false or GetSimulationElapsedTime() >= ReadyDeadline) { break }
            Sleep(0.2)

        StartRoomCountdown(FinalIndex)

    MakePlayerSpectator(Agent : agent) : void =
        if (set IsGauntletSpectator[Agent] = true):
            HideRoomStatus(Agent)
            spawn{ MovePlayerToSpectatorArea(Agent) }

    MovePlayerToSpectatorArea(Agent : agent)<suspends> : void =
        Target := SpectatorTeleporter.GetTransform()
        RespawnDeadline := GetSimulationElapsedTime() + 2.0
        var RespawnRequested : logic = false
        loop:
            if (IsGauntletSpectator[Agent] = false) { return }
            if (FC := Agent.GetFortCharacter[], FC.IsActive[]):
                if (FC.TeleportTo[Target.Translation, Target.Rotation]):
                    SubscribeToEliminations(Agent, FC)
                    WeaponStripper.Remove(Agent)
                    FC.SetVulnerability(true)
                    if (IsFinalShowdownActive = false):
                        SpectatorGranter.GrantItem(Agent)
                    return
            else if (RespawnRequested = false, GetSimulationElapsedTime() >= RespawnDeadline):
                set RespawnRequested = true
                Agent.Respawn(Target.Translation, Target.Rotation)
            Sleep(0.2)


    # ==========================================
    # UI, HUD & COUNTDOWN MANAGEMENT
    # ==========================================

    StartRoomCountdown(RoomIndex : int)<suspends> : void =
        var TimeRemaining : int = 5
        set RoomSequence += 1
        Sequence := RoomSequence
        if (HUD := RoomHUDMessages[RoomIndex]):
            HUD.Hide()
        loop:
            if (TimeRemaining <= 0 or RoundInProgress = false or RoomSequence <> Sequence) { break }

            for (Agent : GetPlayspace().GetPlayers()):
                if (PlayerRoom := PlayerCurrentRoom[Agent], PlayerRoom = RoomIndex, IsActiveInGame(Agent) = true):
                    if (IsFinalShowdownActive = true):
                        ShowRoomStatus(Agent, ShowdownCountdownText(TimeRemaining))
                    else:
                        ShowRoomStatus(Agent, CountdownText(TimeRemaining))

            Sleep(1.0)
            set TimeRemaining -= 1

        if (RoundInProgress = true, RoomSequence = Sequence):
            set RoomScoringOpen = true
            set RoomDeadline = GetSimulationElapsedTime() + RoomTimeLimitSeconds
            for (Agent : GetPlayspace().GetPlayers()):
                if (PlayerRoom := PlayerCurrentRoom[Agent], PlayerRoom = RoomIndex, IsActiveInGame(Agent) = true):
                    if (set PlayerIsQualified[Agent] = false):
                        if (IsFinalShowdownActive = false):
                            GrantWeaponForRoom(Agent, RoomIndex)
                        else if (ShowdownArrived[Agent] = true, Character := Agent.GetFortCharacter[]):
                            Character.SetVulnerability(true)
                            GrantWeaponForRoom(Agent, RoomIndex)
                        UpdateRoomHUD(Agent, RoomIndex, GetPlayerKills(Agent))
            SetPracticeRoom(RoomIndex)
            if (IsFinalShowdownActive = true):
                CheckRoundEndCondition()
            else:
                spawn{ RunRoomTimer(RoomIndex, Sequence) }

    GetRequiredLobbyPlayers() : int =
        if (SoloTestMode = true) { return 1 }
        return LobbyRequiredPlayers

    RefreshLobbyHUD() : void =
        for (Player : GetPlayspace().GetPlayers()):
            if (IsInLobby(Player) = true):
                UpdateLobbyHUD(Player)

    UpdateLobbyHUD(Agent : agent) : void =
        if (LobbyCountdownRemaining > 0):
            LobbyHUD.SetText(LobbyCountdownText(LobbyCountdownRemaining))
        else:
            LobbyHUD.SetText(LobbyWaitingText(LobbyPlayerCount, GetRequiredLobbyPlayers()))
        LobbyHUD.Show(Agent)

    ShowRoomStatus(Agent : agent, StatusText : message) : void =
        if (Player := player[Agent], PlayerUI := GetPlayerUI[Player]):
            if (Existing := RoomStatusWidgets[Player]):
                Existing.Text.SetText(StatusText)
                Visibility := Existing.Root.GetVisibility()
                if (Visibility <> widget_visibility.Visible):
                    Existing.Root.SetVisibility(widget_visibility.Visible)
            else:
                Status := MakeRoomStatusWidget(StatusText)
                if (set RoomStatusWidgets[Player] = Status):
                    PlayerUI.AddWidget(Status.Root)

    HideRoomStatus(Agent : agent) : void =
        if (Player := player[Agent], Status := RoomStatusWidgets[Player]):
            Status.Root.SetVisibility(widget_visibility.Collapsed)

    RemoveRoomStatus(Player : player) : void =
        if (Status := RoomStatusWidgets[Player]):
            if (PlayerUI := GetPlayerUI[Player]):
                PlayerUI.RemoveWidget(Status.Root)
            var Remaining : [player]room_status_widget = map{}
            for (Other -> OtherStatus : RoomStatusWidgets, Other <> Player):
                if (set Remaining[Other] = OtherStatus) {}
            set RoomStatusWidgets = Remaining

    UpdateRoomHUD(Agent : agent, RoomIndex : int, Kills : int) : void =
        RequiredKills := GetKillsRequiredForRoom(RoomIndex)
        if (IsFinalShowdownActive = true):
            if (SoloTestMode = true):
                ShowRoomStatus(Agent, RoomStatusText(Kills, RequiredKills))
            else:
                HideRoomStatus(Agent)
            return

        Spots := GetTargetQuota(RoomIndex) - GetPlayersInRoomCount(RoomIndex + 1)
        Seconds := if (Remaining := Ceil[RoomDeadline - GetSimulationElapsedTime()], Remaining > 0) then Remaining else 0
        if (SuddenDeathKills >= 0):
            if (Kills = SuddenDeathKills):
                ShowRoomStatus(Agent, SuddenDeathText(Seconds))
            else:
                ShowRoomStatus(Agent, SuddenDeathWaitingText(Seconds))
        else:
            ShowRoomStatus(Agent, QualificationRaceText(Kills, RequiredKills, Spots, Seconds))

    # ==========================================
    # VICTORY & RESET FLOW
    # ==========================================

    CheckRoundEndCondition() : void =
        ActiveCount := CheckRemainingActivePlayersCount()
        if (SoloTestMode = true, ActiveCount = 1) { return }
        if (ActiveCount <= 1 and RoundInProgress = true):
            var LastPlayerStanding : ?agent = false
            for (Agent : GetPlayspace().GetPlayers()):
                if (IsActiveInGame(Agent) = true):
                    set LastPlayerStanding = option{Agent}

            if (Winner := LastPlayerStanding?):
                HandleVictory(Winner)
            else:
                ResetMatchToLobby()

    HandleVictory(Winner : agent) : void =
        if (VictoryInProgress = true) { return }
        set VictoryInProgress = true
        spawn{ HandleVictorySequence(Winner) }

    HandleVictorySequence(Winner : agent)<suspends> : void =
        Sequence := RoomSequence
        Print("WE HAVE A WINNER!")
        for (Agent : GetPlayspace().GetPlayers()):
            HideRoomStatus(Agent)
            if (CurrentRoom := PlayerCurrentRoom[Agent], CurrentRoom < RoomHUDMessages.Length, HUD := RoomHUDMessages[CurrentRoom]):
                HUD.SetText(VictoryText())
                HUD.Show(Agent)

        Sleep(4.0)
        if (RoomSequence = Sequence, VictoryInProgress = true):
            ResetMatchToLobby()

    ResetMatchToLobby() : void =
        Print("Resetting match state and returning to lobby...")
        set RoundInProgress = false
        set IsFinalShowdownActive = false
        set LobbySequenceStarted = false
        set LobbyCountdownId += 1
        set LobbyCountdownRemaining = 0
        set LobbyPlayerCount = 0
        set RoomSequence += 1
        set RoomScoringOpen = false
        set SuddenDeathKills = -1
        set ShowdownArrived = map{}
        set VictoryInProgress = false
        SetPracticeRoom(-1)
        set KillOrder = map{}
        set NextKillOrder = 0

        set PlayerCurrentRoom = map{}
        set PlayerKillsInCurrentRoom = map{}
        set PlayerIsQualified = map{}
        set RoomTargetQuota = map{}
        set ActiveGamePlayers = map{}
        set ActiveRoomGranterIndices = map{}

        if (RoomHUDMessages.Length > 0):
            for (I := 0 .. RoomHUDMessages.Length - 1):
                if (HUD := RoomHUDMessages[I]) { HUD.Hide() }

        for (Agent : GetPlayspace().GetPlayers()):
            HideRoomStatus(Agent)
            if (set IsGauntletSpectator[Agent] = false, set InLobby[Agent] = false):
                WeaponStripper.Remove(Agent)
                InitializePlayerInLobby(Agent)


    # ==========================================
    # HELPER & QUERY METHODS
    # ==========================================



    CheckRemainingActivePlayersCount()<transacts> : int =
        var ActiveCount : int = 0
        for (Agent : GetPlayspace().GetPlayers()):
            if (IsActiveInGame(Agent) = true):
                set ActiveCount += 1
        return ActiveCount

    GrantWeaponForRoom(Agent : agent, RoomIndex : int) : void =
        Pools := array{Room1GranterPool, Room2GranterPool, Room3GranterPool, Room4GranterPool, Room5GranterPool}
        if (SelectedGranterIndex := ActiveRoomGranterIndices[RoomIndex]):
            if (TargetPool := Pools[RoomIndex], Granter := TargetPool[SelectedGranterIndex]):
                Granter.GrantItem(Agent)

    GetKillsRequiredForRoom(RoomIndex : int)<transacts> : int =
        if (Req := RoomKillRequirements[RoomIndex]) { return Req }
        return 1

    GetPlayerKills(Agent : agent) : int =
        if (Kills := PlayerKillsInCurrentRoom[Agent]) { return Kills }
        return 0



    GetTargetQuota(RoomIndex : int)<transacts> : int =
        if (Quota := RoomTargetQuota[RoomIndex]) { return Quota }
        return 1

    GetPlayersInRoomCount(RoomIndex : int)<transacts> : int =
        var Count : int = 0
        for (Agent : GetPlayspace().GetPlayers()):
            if (PlayerRoom := PlayerCurrentRoom[Agent], PlayerRoom = RoomIndex, IsActiveInGame(Agent) = true):
                set Count += 1
        return Count

    IsInLobby(Agent : agent)<transacts> : logic =
        if (Val := InLobby[Agent]) { return Val }
        return false

    IsActiveInGame(Agent : agent)<transacts> : logic =
        if (Val := ActiveGamePlayers[Agent]) { return Val }
        return false

    IsQualified(Agent : agent)<transacts> : logic =
        if (Val := PlayerIsQualified[Agent]) { return Val }
        return false
