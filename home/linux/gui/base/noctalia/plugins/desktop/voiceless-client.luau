local client = {}

client.find = table.concat({
    'if [ -x "$HOME/.local/bin/voiceless-ui" ]; then BIN="$HOME/.local/bin/voiceless-ui";',
    'elif [ -x "$HOME/work/voiceless/voiceless-ui/target/release/voiceless-ui" ]; then BIN="$HOME/work/voiceless/voiceless-ui/target/release/voiceless-ui";',
    'else printf "%s\\n" "找不到 voiceless-ui" >&2; exit 127; fi;',
}, " ")

local opening = false
function client.open(onSuccess)
    if opening then return end
    opening = true
    local started = noctalia.runAsync({ "sh", "-c", client.find .. [=[
        if [ -n "$NIRI_SOCKET" ]; then
            id=$(niri msg --json windows | jq -r 'first(.[] | select(.app_id == "dev.voiceless.ui") | .id) // empty') || exit 1
            if [ -n "$id" ]; then exec niri msg action focus-window --id "$id"; fi
        elif [ -n "$SWAYSOCK" ] && swaymsg -q '[app_id="^dev[.]voiceless[.]ui$"] focus'; then
            exit 0
        fi
        exec setsid -f "$BIN" --tab overview >/dev/null 2>&1
    ]=] }, function(result)
        opening = false
        if result.exitCode ~= 0 then
            noctalia.notifyError("Voiceless · 详情", result.stderr or "无法打开详情")
        elseif onSuccess then
            onSuccess()
        end
    end)
    if not started then
        opening = false
        noctalia.notifyError("Voiceless · 详情", "无法启动 voiceless-ui")
    end
end

return client
