local home = os.getenv("HOME") or "/home/teevik"
local config_dir = (os.getenv("XDG_CONFIG_HOME") or home .. "/.config") .. "/hypr"

package.path = "/run/current-system/sw/share/hyprland/split-monitor-workspaces/?.lua;" .. package.path
local smw = require("split-monitor-workspaces")

-- nwg-displays owns monitors.lua (mode, position, scale) and rewrites it on
-- every apply, so colour settings are merged into its rules here instead.
local monitor_overrides = {
  -- Always-on HDR for the Samsung Odyssey G85SB (QD-OLED, HDR True Black 400).
  -- Disabled for now; uncomment the entry to turn it back on.
  -- ["DP-1"] = {
  --   bitdepth = 10,
  --   cm = "hdr",
  --   -- Brightness of SDR white in nits; the default of 80 is too dim for a desktop.
  --   -- The panel holds about 250 nits full-screen before its brightness limiter dims it.
  --   sdr_max_luminance = 200,
  --   -- SDR black maps to OLED black instead of the 0.2 nit LCD default.
  --   sdr_min_luminance = 0.005,
  --   -- Decode SDR as gamma 2.2, which is what it was authored on; the piecewise
  --   -- sRGB default lifts shadows and looks washed out on OLED.
  --   sdr_eotf = "gamma22",
  --   -- The panel's EDID advertises a 400 nit peak. With "Peak Brightness: High"
  --   -- set in the monitor's menu it reaches about 1000; tell apps so by adding
  --   -- max_luminance = 1000 here.
  -- },
}

local define_monitor = hl.monitor
hl.monitor = function(rule)
  for key, value in pairs(monitor_overrides[rule.output] or {}) do
    rule[key] = value
  end
  return define_monitor(rule)
end
dofile(config_dir .. "/monitors.lua")
hl.monitor = define_monitor
dofile(config_dir .. "/workspaces.lua")

hl.on("hyprland.start", function()
  hl.exec_cmd("uwsm app -- 1password --silent")
  hl.exec_cmd("hyprland-lid-handler")
  -- Reopens the windows from the last session, then saves them as they change.
  -- Apps autostarted here as well can open twice, since hyprsession may start
  -- before their windows appear.
  hl.exec_cmd("uwsm app -- hyprsession")
end)

hl.config({
  cursor = {
    inactive_timeout = 10,
  },

  render = {
    -- Never switch a monitor into HDR for a fullscreen window: the modeset
    -- blanks the display, and Electron apps trigger it on every fullscreen.
    cm_auto_hdr = 0,
  },

  misc = {
    disable_hyprland_logo = true,
    force_default_wallpaper = 1,
    focus_on_activate = true,
    animate_manual_resizes = true,
    close_special_on_empty = false,
    on_focus_under_fullscreen = 2,
    middle_click_paste = false,
    -- Adaptive sync only for fullscreen windows with game or video content.
    vrr = 3,
  },

  input = {
    kb_layout = "us,no",
    kb_options = "grp:alt_shift_toggle,ctrl:nocaps",
    follow_mouse = 1,
    natural_scroll = false,
    sensitivity = 0,

    touchpad = {
      natural_scroll = true,
      disable_while_typing = false,
    },
  },

  xwayland = {
    force_zero_scaling = true,
  },

  general = {
    layout = "dwindle",
    gaps_in = 8,
    gaps_out = 12,
    border_size = 2,
    -- Master switch for tearing; only windows with the immediate rule tear.
    allow_tearing = true,

    col = {
      active_border = "rgb(eba0ac)",
      inactive_border = "rgba(eba0ac30)",
    },
  },

  dwindle = {
    preserve_split = true,
    smart_split = true,
  },

  master = {
    orientation = "center",
    slave_count_for_center_master = 0,
  },

  decoration = {
    rounding = 4,
    dim_inactive = true,
    dim_strength = 0,
    dim_special = 0.5,

    shadow = {
      enabled = true,
      offset = { 0, 5 },
      range = 50,
      render_power = 3,
      color = "rgba(1a1a1a1a)",
    },

    blur = {
      enabled = true,
      size = 10,
      passes = 3,
      new_optimizations = true,
      xray = true,
      special = true,
    },
  },
})

hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

hl.curve("default", { type = "bezier", points = { { 0.05, 0.9 }, { 0.1, 1.05 } } })

hl.animation({ leaf = "windows", enabled = true, speed = 7, bezier = "default" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 7, bezier = "default", style = "popin 80%" })
hl.animation({ leaf = "border", enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "borderangle", enabled = true, speed = 8, bezier = "default" })
hl.animation({ leaf = "fade", enabled = true, speed = 7, bezier = "default" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 6, bezier = "default" })

smw.setup({
  workspace_count = 10,
  monitor_priority = { "HDMI-A-1", "DP-1" },
  keep_focused = true,
  enable_notifications = false,
  enable_persistent_workspaces = true,
})

local float_classes =
"^(feh|yad|nm-connection-editor|pavucontrolk|xfce-polkit|kvantummanager|qt5ct|VirtualBox Manager|qemu|Qemu-system-x86_64|1Password|org.gnome.Calculator|org.gnome.Nautilus|pavucontrol|nm-connection-editor|blueberry.py|org.gnome.Settings|org.gnome.design.Palette|Color Picker|xdg-desktop-portal|xdg-desktop-portal-gnome|de.haeckerfelix.Fragments)$"

hl.window_rule({ name = "float-common-dialogs", match = { class = float_classes }, float = true })
hl.window_rule({
  name = "float-obsidian-dialogs",
  match = { class = "^md\\.Obsidian$", title = "^(Settings|Community themes|Community plugins) - .*$" },
  float = true,
})
hl.window_rule({ name = "center-feh", match = { class = "^(feh)$" }, center = true })
hl.window_rule({
  name = "suppress-libreoffice-maximize",
  match = { class = "^(libreoffice.*)$" },
  suppress_event = "maximize",
})
-- Steam's dropdown and context menus are separate untitled windows. They close
-- as soon as they lose focus and can open at 0x0. Keep these rules off the main
-- window, or it holds focus whenever it is visible.
hl.window_rule({
  name = "steam-menus",
  match = { class = "^steam$", title = "^$" },
  stay_focused = true,
  min_size = { 1, 1 },
})
hl.window_rule({
  name = "steam-float-dialogs",
  match = { class = "^steam$", title = "^(Friends List|Steam Settings|Screenshot Manager|Add Non-Steam Game|Game Servers)$" },
  float = true,
  center = true,
})
hl.window_rule({
  -- Steam's "friend is online" and achievement toasts.
  name = "steam-toasts",
  match = { class = "^steam$", title = "^notificationtoasts_\\d+_desktop$" },
  float = true,
  no_focus = true,
  no_initial_focus = true,
  move = { "monitor_w - window_w - 12", "monitor_h - window_h - 12" },
})
hl.window_rule({
  name = "steam-big-picture",
  match = { class = "^steam$", title = "^Steam Big Picture Mode$" },
  fullscreen = true,
})
hl.window_rule({
  -- Proton games. Native Linux games use their own class and are not matched.
  -- The game content type turns on VRR for them (misc.vrr = 3), and immediate
  -- lets them tear rather than wait for vblank (general.allow_tearing).
  name = "steam-games",
  match = { class = "^steam_app_\\d+$" },
  content = "game",
  idle_inhibit = "fullscreen",
  immediate = true,
})
hl.window_rule({
  name = "pin-solidtime-widget",
  match = { class = "^solidtime$", float = true },
  pin = true,
})

hl.layer_rule({
  name = "noctalia",
  match = { namespace = "^noctalia-(bar-.+|notification|dock|panel|attached-panel|osd|window-switcher)$" },
  no_anim = true,
  blur = true,
  ignore_alpha = 0.5,
})
hl.window_rule({
  name = "noctalia-settings",
  match = { class = "^dev\\.noctalia\\.Noctalia$" },
  float = true,
})

local function exec(command)
  return hl.dsp.exec_cmd(command)
end

hl.bind("SUPER + SHIFT + Return", exec("uwsm app -- kitty"))
hl.bind("SUPER + Return", exec("hyprland-scratchpad toggle-exec --name terminal --exec 'uwsm app -- kitty'"))

hl.bind("SUPER + D", exec("uwsm app -- tofi-drun --drun-launch=true"))
hl.bind("SUPER + SHIFT + D", exec("noctalia msg panel-toggle launcher"))
hl.bind("SUPER + CTRL + D", exec("uwsm app -- tofi-drun --drun-launch=true"))
hl.bind("SUPER + comma", exec("noctalia msg settings-toggle"))
hl.bind("SUPER + W", exec("uwsm app -- google-chrome-stable"))
hl.bind("SUPER + F", exec("uwsm app -- nautilus"))
hl.bind("SUPER + E", exec("uwsm app -- zeditor"))
-- Bring the existing T3 window here; pressing again while focused hides it.
hl.bind("SUPER + Z", function()
  local window = hl.get_window("class:^com[.]t3tools[.]T3Code$")
  if not window then
    hl.exec_cmd("uwsm app -- t3code-desktop")
    return
  end

  local active = hl.get_active_window()
  if active and active.address == window.address then
    hl.dispatch(hl.dsp.window.move({ workspace = "special:t3code", window = window, follow = false }))
  else
    hl.dispatch(hl.dsp.window.move({ workspace = hl.get_active_workspace(), window = window, follow = false }))
    hl.dispatch(hl.dsp.focus({ window = window }))
  end
end)
hl.bind("SUPER + Backspace", exec("hyprland-scratchpad toggle-exec --name discord --exec 'uwsm app -- discord-phoenix'"))
hl.bind("SUPER + M", exec("hyprland-scratchpad toggle-exec --name spotify --exec 'uwsm app -- spotify'"))
hl.bind("SUPER + S", exec("noctalia msg panel-toggle control-center"))

hl.bind("Print", exec("XDG_SCREENSHOTS_DIR=" .. home .. "/Pictures/Screenshots grimblast --notify copysave output"))
hl.bind("CTRL + SHIFT + 2", hl.dsp.global("com.t3tools.T3Code:capture-window"))
hl.bind(
  "CTRL + Print",
  exec("XDG_SCREENSHOTS_DIR=" .. home .. "/Pictures/Screenshots grimblast --notify copysave area")
)
hl.bind(
  "SUPER + SHIFT + S",
  exec("XDG_SCREENSHOTS_DIR=" .. home .. "/Pictures/Screenshots grimblast --notify copysave area")
)

hl.bind("SUPER + Q", hl.dsp.window.close())
hl.bind("CTRL + ALT + Delete", hl.dsp.exit())
hl.bind("SUPER + A", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }))
hl.bind("SUPER + Space", hl.dsp.window.float({ action = "toggle" }))
hl.bind("SUPER + SHIFT + Q", exec("poweroff"))

hl.bind("SUPER + Escape", exec("hyprland-lock"))

hl.bind("XF86MonBrightnessUp", exec("brightnessctl s --min-value=10 --exponent=2 7%+"), { repeating = true })
hl.bind("XF86MonBrightnessDown", exec("brightnessctl s --min-value=10 --exponent=2 7%-"), { repeating = true })
hl.bind("XF86AudioRaiseVolume", exec("wpctl set-volume @DEFAULT_AUDIO_SINK@ 10%+"), { repeating = true })
hl.bind("XF86AudioLowerVolume", exec("wpctl set-volume @DEFAULT_AUDIO_SINK@ 10%-"), { repeating = true })
hl.bind("XF86AudioMute", exec("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"))
hl.bind("XF86AudioNext", exec("playerctl next"))
hl.bind("XF86AudioPrev", exec("playerctl previous"))
hl.bind("XF86AudioPlay", exec("playerctl play-pause"))
hl.bind("XF86AudioStop", exec("playerctl stop"))

hl.bind("SUPER + mouse_down", smw.cycle_workspaces("prev"))
hl.bind("SUPER + mouse_up", smw.cycle_workspaces("next"))
hl.bind("mouse_right", smw.cycle_workspaces("next"))
hl.bind("mouse_left", smw.cycle_workspaces("prev"))
hl.bind("SUPER + Tab", smw.cycle_workspaces("next"))
hl.bind("SUPER + SHIFT + Tab", smw.cycle_workspaces("prev"))

-- Vim keys alongside arrows, so a split keyboard needs no arrow layer
local resize_step = 60
local directions = {
  { keys = { "left", "H" }, dir = "l", x = -resize_step, y = 0 },
  { keys = { "down", "J" }, dir = "d", x = 0, y = resize_step },
  { keys = { "up", "K" }, dir = "u", x = 0, y = -resize_step },
  { keys = { "right", "L" }, dir = "r", x = resize_step, y = 0 },
}

for _, d in ipairs(directions) do
  for _, key in ipairs(d.keys) do
    hl.bind("SUPER + " .. key, hl.dsp.focus({ direction = d.dir }))
    hl.bind("SUPER + SHIFT + " .. key, hl.dsp.window.move({ direction = d.dir }))
    hl.bind(
      "SUPER + CTRL + " .. key,
      hl.dsp.window.resize({ x = d.x, y = d.y, relative = true }),
      { repeating = true }
    )
  end
end

hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind("SUPER + SHIFT + mouse:272", hl.dsp.window.resize(), { mouse = true })

-- Resize mode: SUPER + R, then hjkl/arrows without holding anything; Escape or Return to leave
hl.bind("SUPER + R", hl.dsp.submap("resize"))
hl.define_submap("resize", function()
  for _, d in ipairs(directions) do
    for _, key in ipairs(d.keys) do
      hl.bind(key, hl.dsp.window.resize({ x = d.x, y = d.y, relative = true }), { repeating = true })
    end
  end
  hl.bind("Escape", hl.dsp.submap("reset"))
  hl.bind("Return", hl.dsp.submap("reset"))
end)

for i = 1, smw.get_amount_of_workspaces() do
  local workspace = tostring(i)
  local key = workspace
  if key == "10" then
    key = "0"
  end

  hl.bind("SUPER + " .. key, smw.workspace(workspace))
  hl.bind("SUPER + SHIFT + " .. key, smw.move_to_workspace_silent(workspace))
end
