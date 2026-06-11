local wezterm = require("wezterm")
local act = wezterm.action

-- Launcher choices（InputSelector・コマンドパレット共通）
local launcher_choices = {
  { label = "Lazygit", command = "lazygit", icon = "md_git" },
  { label = "Neovim", command = "nvim", icon = "md_file_edit" },
  { label = "Shell", command = "zsh", icon = "md_console" },
}

-- オーバーレイペインでコマンドを実行するヘルパー関数
local function spawn_overlay_pane(command)
  return wezterm.action_callback(function(window, pane)
    local new_pane = pane:split({
      direction = "Bottom",
      size = 1.0,
      args = { os.getenv("SHELL") or "zsh", "-lc", command },
    })
    window:perform_action(act.TogglePaneZoomState, new_pane)
  end)
end

-- Claude Code pane切り替えの pending処理（ウィンドウIDごとに独立したファイル）
-- Phase 1: target ファイル → SwitchToWorkspace → activate ファイルに pane_id を書く
-- Phase 2: activate ファイル（前 tick 書き込み済み）→ pane:activate()
wezterm.on("update-right-status", function(window, pane)
  local win_id        = tostring(window:window_id())
  local target_file   = "/tmp/wezterm_claude_target_"   .. win_id
  local activate_file = "/tmp/wezterm_claude_activate_" .. win_id

  -- Phase 2: workspace 切り替え完了後に pane を activate（前 tick で書いたファイル）
  local fa = io.open(activate_file, "r")
  if fa then
    local pid = fa:read("l")
    fa:close()
    os.remove(activate_file)
    if pid then
      local t = wezterm.mux.get_pane(tonumber(pid))
      if t then t:activate() end
    end
  end

  -- Phase 1: workspace 切り替えを実行し、pane_id の activate を次 tick に委譲
  local f = io.open(target_file, "r")
  if f then
    local pane_id_str = f:read("l")
    local workspace   = f:read("l")
    local source_ws   = f:read("l")
    f:close()
    os.remove(target_file)
    if pane_id_str and workspace and source_ws then
      if workspace ~= source_ws then
        window:perform_action(act.SwitchToWorkspace({ name = workspace }), pane)
      end
      -- activate は次 tick に委譲（SwitchToWorkspace の完了を待つ）
      local fw = io.open(activate_file, "w")
      if fw then fw:write(pane_id_str); fw:close() end
    end
  end

  local parts = {}

  local name = window:active_key_table()
  if name then
    table.insert(parts, "TABLE: " .. name)
  end

  local tab = window:active_tab()
  if not tab then return end
  local panes = tab:panes_with_info()
  local pane_index = 0
  for i, p in ipairs(panes) do
    if p.is_active then
      pane_index = i - 1
      break
    end
  end
  table.insert(parts, "PANE: " .. pane_index)

  window:set_right_status(table.concat(parts, "  |  "))
end)

return {
  launcher_choices = launcher_choices,
  spawn_overlay_pane = spawn_overlay_pane,
  keys = {
    {
      -- 検索
      key = 'f', mods = 'CMD', action = act.Search('CurrentSelectionOrEmptyString')
    },
    {
      -- workspaceの切り替え
      key = "w",
      mods = "LEADER",
      action = act.ShowLauncherArgs({ flags = "WORKSPACES", title = "Select workspace" }),
    },
    {
      --workspaceの名前変更
      key = "$",
      mods = "LEADER",
      action = act.PromptInputLine({
        description = "(wezterm) Set workspace title:",
        action = wezterm.action_callback(function(win, pane, line)
          if line then
            wezterm.mux.rename_workspace(wezterm.mux.get_active_workspace(), line)
          end
        end),
      }),
    },
    {
      key = "W",
      mods = "LEADER|SHIFT",
      action = act.PromptInputLine({
        description = "(wezterm) Create new workspace:",
        action = wezterm.action_callback(function(window, pane, line)
          if line then
            window:perform_action(
              act.SwitchToWorkspace({
                name = line,
              }),
              pane
            )
          end
        end),
      }),
    },
    -- オーバーレイ起動 (leader + o)
    {
      key = "o",
      mods = "LEADER",
      action = act.InputSelector({
        title = "Overlay",
        choices = (function()
          local choices = {}
          for _, item in ipairs(launcher_choices) do
            table.insert(choices, { label = item.label, id = item.command })
          end
          return choices
        end)(),
        action = wezterm.action_callback(function(window, pane, id, label)
          if not id then return end
          window:perform_action(spawn_overlay_pane(id), pane)
        end),
      }),
    },

    -- コマンドパレット表示
    { key = "p", mods = "SUPER", action = act.ActivateCommandPalette },
    -- Tab移動
    { key = "Tab", mods = "CTRL", action = act.ActivateTabRelative(1) },
    { key = "Tab", mods = "SHIFT|CTRL", action = act.ActivateTabRelative(-1) },
    -- Tab入れ替え
    { key = "{", mods = "LEADER", action = act({ MoveTabRelative = -1 }) },
    -- Tab新規作成（レイアウト選択）
    {
      key = "t",
      mods = "SUPER",
      action = spawn_overlay_pane([[
        layouts=$(cat <<'LAYOUTS'
single	Single        (no split)
h50	Horizontal    50 : 50
dev	Dev           65 : 35  (main | side)
triple	Triple        65 : 35  (main | side top/bottom)
quad	Quad          2 × 2    (50:50 / 50:50)
LAYOUTS
        )
        choice=$(printf '%s' "$layouts" | fzf --delimiter=$'\t' --with-nth=2 --prompt='Layout > ')
        [ -z "$choice" ] && exit 0
        id=$(printf '%s' "$choice" | cut -f1)
        new_pane=$(wezterm cli spawn)
        case "$id" in
          h50)
            wezterm cli split-pane --pane-id "$new_pane" --right --percent 50
            ;;
          dev)
            wezterm cli split-pane --pane-id "$new_pane" --right --percent 35
            ;;
          triple)
            right=$(wezterm cli split-pane --pane-id "$new_pane" --right --percent 35)
            wezterm cli split-pane --pane-id "$right" --bottom --percent 50
            ;;
          quad)
            right=$(wezterm cli split-pane --pane-id "$new_pane" --right --percent 50)
            wezterm cli split-pane --pane-id "$new_pane" --bottom --percent 50
            wezterm cli split-pane --pane-id "$right" --bottom --percent 50
            ;;
        esac
        wezterm cli activate-pane --pane-id "$new_pane"
      ]]),
    },
    -- Tabを閉じる
    { key = "w", mods = "SUPER", action = act({ CloseCurrentTab = { confirm = true } }) },
    { key = "}", mods = "LEADER", action = act({ MoveTabRelative = 1 }) },

    -- 画面最大化切り替え（macOSフルスクリーンではなくウィンドウ最大化）
    {
      key = "Enter",
      mods = "ALT",
      action = wezterm.action_callback(function(window, pane)
        window:maximize()
      end),
    },

    -- コピーモード
    -- { key = 'X', mods = 'LEADER', action = act.ActivateKeyTable{ name = 'copy_mode', one_shot =false }, },
    { key = "[", mods = "LEADER", action = act.ActivateCopyMode },
    -- コピー
    { key = "c", mods = "SUPER", action = act.CopyTo("Clipboard") },
    -- 貼り付け
    { key = "v", mods = "SUPER", action = act.PasteFrom("Clipboard") },
    -- ターミナル履歴クリア
    { key = "k", mods = "SUPER", action = act.ClearScrollback("ScrollbackAndViewport") },

    -- Pane作成 leader + r or d
    { key = "b", mods = "LEADER", action = act.SplitVertical({ domain = "CurrentPaneDomain" }) },
    { key = "r", mods = "LEADER", action = act.SplitHorizontal({ domain = "CurrentPaneDomain" }) },
    -- Paneを閉じる leader + x
    { key = "x", mods = "LEADER", action = act({ CloseCurrentPane = { confirm = true } }) },
    -- Pane移動 leader + hlkj
    { key = "h", mods = "LEADER", action = act.ActivatePaneDirection("Left") },
    { key = "l", mods = "LEADER", action = act.ActivatePaneDirection("Right") },
    { key = "k", mods = "LEADER", action = act.ActivatePaneDirection("Up") },
    { key = "j", mods = "LEADER", action = act.ActivatePaneDirection("Down") },
    -- Pane選択
    { key = "p", mods = "LEADER", action = act.PaneSelect },
    -- 選択中のPaneのみ表示
    { key = "z", mods = "LEADER", action = act.TogglePaneZoomState },

    -- フォントサイズ切替
    { key = "+", mods = "CTRL", action = act.IncreaseFontSize },
    { key = "-", mods = "CTRL", action = act.DecreaseFontSize },
    -- フォントサイズのリセット
    { key = "0", mods = "CTRL", action = act.ResetFontSize },

    -- タブ切替 Cmd + 数字
    { key = "1", mods = "SUPER", action = act.ActivateTab(0) },
    { key = "2", mods = "SUPER", action = act.ActivateTab(1) },
    { key = "3", mods = "SUPER", action = act.ActivateTab(2) },
    { key = "4", mods = "SUPER", action = act.ActivateTab(3) },
    { key = "5", mods = "SUPER", action = act.ActivateTab(4) },
    { key = "6", mods = "SUPER", action = act.ActivateTab(5) },
    { key = "7", mods = "SUPER", action = act.ActivateTab(6) },
    { key = "8", mods = "SUPER", action = act.ActivateTab(7) },
    { key = "9", mods = "SUPER", action = act.ActivateTab(-1) },

    -- WezTermログ表示 leader + L
    {
      key = "l",
      mods = "LEADER|SHIFT",
      action = spawn_overlay_pane([[
        logfile=$(ls -t ~/.local/share/wezterm/wezterm-gui-log-*.txt 2>/dev/null | head -1)
        [ -z "$logfile" ] && { echo "No WezTerm log files found"; read -r; exit 1; }
        tail -f "$logfile"
      ]]),
    },

    -- Claude Code pane一覧 leader + m
    {
      key = "m",
      mods = "LEADER",
      action = spawn_overlay_pane([[
        CLAUDE="$(command -v claude)"
        WZ="$(command -v wezterm)"
        [ -z "$CLAUDE" ] && { echo "ERROR: claude not found in PATH"; read -r; exit 1; }
        [ -z "$WZ"     ] && { echo "ERROR: wezterm not found in PATH"; read -r; exit 1; }
        listfile=$(mktemp)
        tmpfile=$(mktemp)
        errfile=$(mktemp)
        trap 'rm -f "$listfile" "$tmpfile" "$errfile"' EXIT

        _CC="$CLAUDE" _WZ="$WZ" python3 -c "
import json, os, subprocess, sys
CLAUDE  = os.environ['_CC']
WEZTERM = os.environ['_WZ']
try:
    r1 = subprocess.run([WEZTERM, 'cli', 'list', '--format', 'json'], capture_output=True, text=True)
    if not r1.stdout.strip(): raise Exception('wezterm list empty: ' + r1.stderr)
    panes = json.loads(r1.stdout)
    r2 = subprocess.run([CLAUDE, 'agents', '--json'], capture_output=True, text=True)
    if not r2.stdout.strip(): raise Exception('claude agents empty: ' + r2.stderr)
    agents = json.loads(r2.stdout)
    cur_pane_id = os.environ.get('WEZTERM_PANE', '')
    cur_pane = next((p for p in panes if str(p['pane_id']) == cur_pane_id), None)
    if cur_pane is None:
        raise Exception('current pane (WEZTERM_PANE=' + cur_pane_id + ') not found in pane list')
    print('#CUR_WS:'  + cur_pane.get('workspace', 'default'))
    print('#CUR_WIN:' + str(cur_pane['window_id']))
    import re
    pane_by_id = {str(p['pane_id']): p for p in panes}
    home = os.environ.get('HOME', '')
    pids = [str(a['pid']) for a in agents if a.get('pid')]
    pid_to_pane = {}
    if pids:
        try:
            r = subprocess.run(['ps', 'eww', '-p', ','.join(pids)], capture_output=True, text=True)
            for line in r.stdout.splitlines():
                cols = line.split(None, 1)
                if len(cols) == 2 and cols[0].isdigit():
                    m = re.search(r'WEZTERM_PANE=(\d+)', cols[1])
                    if m:
                        k = cols[0]
                        pid_to_pane[k] = m.group(1)
        except Exception:
            pass
    for agent in agents:
        pid = agent.get('pid')
        if not pid:
            continue
        pane_id_str = pid_to_pane.get(str(pid))
        if not pane_id_str or pane_id_str == cur_pane_id:
            continue
        pane = pane_by_id.get(pane_id_str)
        if not pane:
            continue
        status = '⚪ 待機中' if agent['status'] == 'idle' else '🟢 処理中'
        ws  = pane.get('workspace', 'default')
        cwd = agent.get('cwd', '').rstrip('/')
        cwd = cwd.replace(home, '~') if home else cwd
        print(pane_id_str + '|' + ws + '\t' + status + '  [' + ws + ']  Tab:' + str(pane['tab_id']) + '  ' + cwd)
except Exception as e:
    print('ERROR:', e, file=sys.stderr)
    sys.exit(1)
" >"$listfile" 2>"$errfile"

        if [ $? -ne 0 ]; then
          cat "$errfile" && read -r
        else
          current_ws=$(grep '^#CUR_WS:' "$listfile" | cut -d: -f2-)
          current_win=$(grep '^#CUR_WIN:' "$listfile" | cut -d: -f2)
          if [ -z "$current_win" ]; then
            echo "ERROR: current window not found" && read -r
          else
            grep -v '^#CUR_' "$listfile" | fzf --delimiter='\t' --with-nth=2 --prompt='Claude Code > ' >"$tmpfile"
            selected=$(cut -f1 "$tmpfile")
            pane_id="${selected%%|*}"
            workspace="${selected#*|}"
            if [ -n "$pane_id" ]; then
              if [ "$workspace" = "$current_ws" ]; then
                "$WZ" cli activate-pane --pane-id "$pane_id" 2>/dev/null
              else
                printf '%s\n%s\n%s\n' "$pane_id" "$workspace" "$current_ws" > "/tmp/wezterm_claude_target_${current_win}"
              fi
            fi
          fi
        fi
        rm -f "$listfile" "$tmpfile" "$errfile"
      ]]),
    },

    -- コマンドパレット
    { key = "p", mods = "SHIFT|CTRL", action = act.ActivateCommandPalette },
    -- 設定再読み込み
    { key = "r", mods = "SHIFT|CTRL", action = act.ReloadConfiguration },
    -- キーテーブル用
    { key = "s", mods = "LEADER", action = act.ActivateKeyTable({ name = "resize_pane", one_shot = false }) },
    {
      key = "a",
      mods = "LEADER",
      action = act.ActivateKeyTable({ name = "activate_pane", timeout_milliseconds = 1000 }),
    },
  },
  -- キーテーブル
  -- https://wezfurlong.org/wezterm/config/key-tables.html
  key_tables = {
    -- Paneサイズ調整 leader + s
    resize_pane = {
      { key = "h", action = act.AdjustPaneSize({ "Left", 10 }) },
      { key = "l", action = act.AdjustPaneSize({ "Right", 10 }) },
      { key = "k", action = act.AdjustPaneSize({ "Up", 5 }) },
      { key = "j", action = act.AdjustPaneSize({ "Down", 5 }) },

      -- Cancel the mode by pressing escape
      { key = "Enter", action = "PopKeyTable" },
      { key = "Escape", action = "PopKeyTable" },
    },
    activate_pane = {
      { key = "h", action = act.ActivatePaneDirection("Left") },
      { key = "l", action = act.ActivatePaneDirection("Right") },
      { key = "k", action = act.ActivatePaneDirection("Up") },
      { key = "j", action = act.ActivatePaneDirection("Down") },
    },
    -- copyモード leader + [
    copy_mode = {
      -- 移動
      { key = "h", mods = "NONE", action = act.CopyMode("MoveLeft") },
      { key = "j", mods = "NONE", action = act.CopyMode("MoveDown") },
      { key = "k", mods = "NONE", action = act.CopyMode("MoveUp") },
      { key = "l", mods = "NONE", action = act.CopyMode("MoveRight") },
      -- 最初と最後に移動
      { key = "^", mods = "NONE", action = act.CopyMode("MoveToStartOfLineContent") },
      { key = "$", mods = "NONE", action = act.CopyMode("MoveToEndOfLineContent") },
      -- 左端に移動
      { key = "0", mods = "NONE", action = act.CopyMode("MoveToStartOfLine") },
      { key = "o", mods = "NONE", action = act.CopyMode("MoveToSelectionOtherEnd") },
      { key = "O", mods = "NONE", action = act.CopyMode("MoveToSelectionOtherEndHoriz") },
      --
      { key = ";", mods = "NONE", action = act.CopyMode("JumpAgain") },
      -- 単語ごと移動
      { key = "w", mods = "NONE", action = act.CopyMode("MoveForwardWord") },
      { key = "b", mods = "NONE", action = act.CopyMode("MoveBackwardWord") },
      { key = "e", mods = "NONE", action = act.CopyMode("MoveForwardWordEnd") },
      -- ジャンプ機能 t f
      { key = "t", mods = "NONE", action = act.CopyMode({ JumpForward = { prev_char = true } }) },
      { key = "f", mods = "NONE", action = act.CopyMode({ JumpForward = { prev_char = false } }) },
      { key = "T", mods = "NONE", action = act.CopyMode({ JumpBackward = { prev_char = true } }) },
      { key = "F", mods = "NONE", action = act.CopyMode({ JumpBackward = { prev_char = false } }) },
      -- 一番下へ
      { key = "G", mods = "NONE", action = act.CopyMode("MoveToScrollbackBottom") },
      -- 一番上へ
      { key = "g", mods = "NONE", action = act.CopyMode("MoveToScrollbackTop") },
      -- viweport
      { key = "H", mods = "NONE", action = act.CopyMode("MoveToViewportTop") },
      { key = "L", mods = "NONE", action = act.CopyMode("MoveToViewportBottom") },
      { key = "M", mods = "NONE", action = act.CopyMode("MoveToViewportMiddle") },
      -- スクロール
      { key = "b", mods = "CTRL", action = act.CopyMode("PageUp") },
      { key = "f", mods = "CTRL", action = act.CopyMode("PageDown") },
      { key = "d", mods = "CTRL", action = act.CopyMode({ MoveByPage = 0.5 }) },
      { key = "u", mods = "CTRL", action = act.CopyMode({ MoveByPage = -0.5 }) },
      -- 範囲選択モード
      { key = "v", mods = "NONE", action = act.CopyMode({ SetSelectionMode = "Cell" }) },
      { key = "v", mods = "CTRL", action = act.CopyMode({ SetSelectionMode = "Block" }) },
      { key = "V", mods = "NONE", action = act.CopyMode({ SetSelectionMode = "Line" }) },
      -- コピー
      { key = "y", mods = "NONE", action = act.CopyTo("Clipboard") },

      -- コピーモードを終了
      {
        key = "Enter",
        mods = "NONE",
        action = act.Multiple({ { CopyTo = "ClipboardAndPrimarySelection" }, { CopyMode = "Close" } }),
      },
      { key = "Escape", mods = "NONE", action = act.CopyMode("Close") },
      { key = "c", mods = "CTRL", action = act.CopyMode("Close") },
      { key = "q", mods = "NONE", action = act.CopyMode("Close") },
    },
  },
}

