local client = {}

local findBin = table.concat({
    'if [ -x "$HOME/.local/bin/tailctl" ]; then BIN="$HOME/.local/bin/tailctl";',
    'elif [ -x "$HOME/work/tail/target/release/tailctl" ]; then BIN="$HOME/work/tail/target/release/tailctl";',
    'elif command -v tailctl >/dev/null 2>&1; then BIN="$(command -v tailctl)";',
    'else exit 127; fi;',
}, " ")

function client.command(...)
    return { "sh", "-c", findBin .. ' exec "$BIN" "$@"', "tail", ... }
end

function client.summary()
    return { "sh", "-c", 'curl -sf --max-time 2 http://127.0.0.1:5678/api/bar || { ' .. findBin .. ' exec "$BIN" status --json; }' }
end

function client.open()
    noctalia.runAsync(client.command("open"))
end

return client
