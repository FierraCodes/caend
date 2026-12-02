-- Hyprland for the caend login screen (runs as greetd's greeter user, no keybinds on purpose).
-- Copied to /etc/caend-greeter/hyprland.lua by `caend-greeter install`: edit that copy, e.g. for
-- your keyboard layout (input = { kb_layout = "de" }) so the password is typed the same as in your session.
-- Every monitor at scale 1; at start `caend-greeter ui` also mirrors the others onto the first one
hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = 1,
})

hl.config({
    misc = {
        disable_hyprland_logo   = true,
        force_default_wallpaper = 0,
    },
    ecosystem = {
        no_update_news  = true,
        no_donation_nag = true,
    },
})

hl.on("hyprland.start", function()
    hl.exec_cmd("caend-greeter ui")
end)
