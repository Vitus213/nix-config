function installWaylandClipboard() {
  "use strict"

  // Runs synchronously in the default world after Slack exposes desktop.
  // Keep the existing bridge functions in this closure; no IPC is exposed here.
  const clipboard = navigator.clipboard
  const desktopClipboard = window.desktop.clipboard
  const writeImage = desktopClipboard.writeImage.bind(desktopClipboard)
  const writeString = desktopClipboard.writeString.bind(desktopClipboard)
  const checkReceiver = (receiver) => {
    if (receiver !== clipboard) throw new TypeError("Illegal invocation")
  }

  Object.defineProperties(clipboard, {
    writeText: {
      configurable: true,
      writable: true,
      value: async function writeText(text) {
        checkReceiver(this)
        if (arguments.length === 0) throw new TypeError("Clipboard text is required")
        await writeString(String(text))
      },
    },
    write: {
      configurable: true,
      writable: true,
      value: async function write(items) {
        checkReceiver(this)
        const entries = [...items]
        if (entries.length === 0) return
        if (entries.length !== 1) {
          throw new DOMException("Only one clipboard item is supported", "NotAllowedError")
        }
        const item = entries[0]
        if (!(item instanceof ClipboardItem)) throw new TypeError("Expected a ClipboardItem")
        // The transport owns one MIME type. Reject combinations before writing
        // instead of silently dropping another representation or using Chromium.
        if (item.types.length !== 1) {
          throw new DOMException(
            "Clipboard items must have one representation",
            "NotSupportedError"
          )
        }
        const type = item.types[0]
        if (type !== "image/png" && type !== "text/plain") {
          throw new DOMException(`Unsupported clipboard format: ${type}`, "NotSupportedError")
        }
        const blob = await item.getType(type)
        if (type === "text/plain") {
          await writeString(await blob.text())
        } else {
          const bytes = new Uint8Array(await blob.arrayBuffer())
          await writeImage(bytes.toBase64())
        }
      },
    },
  })
}
