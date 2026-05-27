Config = {}

Config.Debug = false
Config.DebugMarkers = true
Config.DebugCommand = 'fingerdebug'

Config.TargetDistance = 0.95
Config.BoneInteractRadius = 0.42
Config.RearHalfThreshold = 0.35
Config.TapAnimDuration = 950
Config.DustingAnimDuration = -1
Config.DustRevealThreshold = 42
Config.AllowAnyoneToUse = true
Config.RequiredAce = 'az_fingerprint.use'
Config.ShowDustOptionWithoutPrint = true
Config.MirrorVehicleSideForTap = true

Config.BoneSides = {
    taillight_l = 'left',
    taillight_r = 'right'
}

Config.TargetIcons = {
    mark = 'fa-solid fa-hand',
    dust = 'fa-solid fa-fingerprint'
}

Config.TargetLabels = {
    mark = 'Leave fingerprint',
    dust = 'Dust for fingerprint'
}

Config.TapAnim = {
    dict = 'gestures@m@standing@casual',
    clips = {
        left = 'gesture_hand_right',
        right = 'gesture_hand_left'
    }
}

Config.DustAnim = {
    dict = 'mini@repair',
    clip = 'fixing_a_ped'
}

Config.Notify = function(data)
    if lib and lib.notify then
        lib.notify(data)
    else
        local msg = ('[%s] %s'):format(data.title or 'Fingerprint', data.description or '')
        print(msg)
    end
end
