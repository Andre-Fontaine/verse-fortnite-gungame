using { /Fortnite.com/UI }
using { /UnrealEngine.com/Temporary/UI }
using { /UnrealEngine.com/Temporary/SpatialMath }
using { /Verse.org/Colors }

room_status_widget := class:
    Root : canvas
    Text : text_block

MakeRoomStatusWidget(StatusText : message) : room_status_widget =
    StatusLabel := text_block:
        DefaultText := StatusText
        DefaultTextColor := color{R := 1.0, G := 1.0, B := 1.0}
        DefaultTextSize := 22.0
        DefaultJustification := text_justification.Center

    Background := color_block:
        DefaultColor := color{R := 0.025, G := 0.045, B := 0.095}
        DefaultOpacity := 0.9
        DefaultDesiredSize := vector2{X := 480.0, Y := 46.0}

    Panel := overlay:
        Slots := array:
            overlay_slot:
                Widget := Background
                HorizontalAlignment := horizontal_alignment.Fill
                VerticalAlignment := vertical_alignment.Fill
            overlay_slot:
                Widget := StatusLabel
                HorizontalAlignment := horizontal_alignment.Center
                VerticalAlignment := vertical_alignment.Center
                Padding := margin{Left := 14.0, Right := 14.0}

    Layout := canvas:
        Slots := array:
            canvas_slot:
                Widget := Panel
                Anchors := anchors:
                    Minimum := vector2{X := 0.5, Y := 0.0}
                    Maximum := vector2{X := 0.5, Y := 0.0}
                Alignment := vector2{X := 0.5, Y := 0.0}
                Offsets := margin{Top := 105.0}
                SizeToContent := true

    room_status_widget{Root := Layout, Text := StatusLabel}
