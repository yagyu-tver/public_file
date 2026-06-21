local wezterm = require("wezterm")
local config = wezterm.config_builder()

config.automatically_reload_config = true
config.status_update_interval = 700
config.font_size = 12.0
config.use_ime = true
config.window_background_opacity = 0.85
config.macos_window_background_blur = 0

----------------------------------------------------
-- Tab
----------------------------------------------------
-- タイトルバーを非表示
config.window_decorations = "RESIZE | MACOS_FORCE_SQUARE_CORNERS"
-- タブバーの表示
config.show_tabs_in_tab_bar = true
-- タブが一つの時は非表示
config.hide_tab_bar_if_only_one_tab = true
-- falseにするとタブバーの透過が効かなくなる
config.use_fancy_tab_bar = false



-- タブバーの透過
config.colors = {
  tab_bar = {
    background = "rgba(0,0,0,0)", -- 全体の背景も透過
    inactive_tab_edge = "none",
  },
  split = "#6F00FF", -- ペイン分割線を紫に
}

-- config.window_frame = {
--   inactive_titlebar_bg = "none",
--   active_titlebar_bg = "none",
-- }

-- タブバーを背景色に合わせる
config.window_background_gradient = {
  colors = { "#000000" },
}

-- タブの追加ボタンを非表示
config.show_new_tab_button_in_tab_bar = false
-- nightlyのみ使用可能
-- タブの閉じるボタンを非表示
config.show_close_tab_button_in_tabs = false

-- タブ同士の境界線を非表示
-- config.colors = {
--   tab_bar = {
--     inactive_tab_edge = "none",
--   },
-- }

-- タブの形をカスタマイズ
-- タブの左側の装飾
-- local SOLID_LEFT_ARROW = wezterm.nerdfonts.ple_lower_right_triangle
-- タブの右側の装飾
-- local SOLID_RIGHT_ARROW = wezterm.nerdfonts.ple_upper_left_triangle

wezterm.on("format-tab-title", function(tab, tabs, panes, config, hover, max_width)
  local background = "#5c6d74"

  local foreground = "#FFFFFF"
  local edge_background = "none"
  -- if tab.is_active then
  --   background = "#ae8b2d"
  --   foreground = "#FFFFFF"
  -- end

  local active_bg   = "#6F00FF"          -- アクティブタブ背景
  local active_fg   = "#ffffff"          -- アクティブタブ文字
  local inactive_bg = "rgba(0,0,0,0)"    -- 非アクティブタブ背景(透明)
  local inactive_fg = "#cccccc"          -- 非アクティブタブ文字
  local hover_bg    = "rgba(80,80,80,0.4)" -- ホバー時にうっすらグレー
  local hover_fg    = "#ffffff"

  -- === 状態による色切り替え ===
  local bg, fg
  if tab.is_active then
    bg, fg = active_bg, active_fg
  elseif hover then
    bg, fg = hover_bg, hover_fg
  else
    bg, fg = inactive_bg, inactive_fg
  end
  local edge_foreground = background
  local index = tab.tab_index + 1
  local title = "  " .. index .. ": " .. wezterm.truncate_right(tab.active_pane.title, max_width - 4) .. "  "
  return {
    { Background = { Color = bg } }, -- ★計算した bg を使う
    { Foreground = { Color = fg } }, -- ★計算した fg を使う
    { Text = title },
  }
end)

----------------------------------------------------
-- keybinds
----------------------------------------------------
config.disable_default_key_bindings = true
local keybinds = require("keybinds")
config.keys = keybinds.keys
config.key_tables = keybinds.key_tables
config.leader = { key = "Space", mods = "CTRL", timeout_milliseconds = 2000 }

----------------------------------------------------
-- Command Palette
----------------------------------------------------
wezterm.on("augment-command-palette", function()
  local entries = {}
  for _, item in ipairs(keybinds.launcher_choices) do
    table.insert(entries, {
      brief = "Launch: " .. item.label,
      icon = item.icon,
      action = keybinds.spawn_overlay_pane(item.command),
    })
  end
  return entries
end)

----------------------------------------------------
-- Pane
----------------------------------------------------
-- 非アクティブペインを暗くして区別
config.inactive_pane_hsb = {
  brightness = 0.6,
}

----------------------------------------------------
-- Border
----------------------------------------------------
config.window_frame = {
  border_left_width = "2px",
  border_right_width = "2px",
  border_bottom_height = "2px",
  border_top_height = "2px",
  border_left_color = "#6F00FF",
  border_right_color = "#6F00FF",
  border_bottom_color = "#6F00FF",
  border_top_color = "#6F00FF",
}

return config

