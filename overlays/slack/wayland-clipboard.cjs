"use strict"

// Keep Chromium out of Wayland selection ownership for Slack's explicit writes.
// wl-copy uses the compositor's data-control protocol, which does not need focus.
const { spawn } = require("node:child_process")
const wlCopy = "@WL_COPY@"

module.exports = (electron) => {
  const usesWayland = () => {
    const platform = electron.app.commandLine.getSwitchValue("ozone-platform")
    if (platform === "x11") return false
    if (platform === "wayland") return true
    return process.env.XDG_SESSION_TYPE === "wayland" && !!process.env.WAYLAND_DISPLAY
  }

  const copy = (type, data) =>
    new Promise((resolve, reject) => {
      // wl-copy forks only after installing the selection. Its background owner
      // inherits stderr, so inherit that descriptor and wait for exit, not close.
      const child = spawn(wlCopy, ["--type", type], {
        stdio: ["pipe", "ignore", "inherit"],
      })
      child.once("error", reject)
      child.stdin.once("error", reject)
      child.once("exit", (code, signal) => {
        if (code === 0) resolve()
        else reject(new Error(`wl-copy failed (${signal || code})`))
      })
      child.stdin.end(data)
    })

  return {
    writeText(text) {
      if (!usesWayland()) return electron.clipboard.writeText(text)
      if (typeof text !== "string")
        return Promise.reject(new TypeError("Clipboard text must be a string"))
      return copy("text/plain;charset=utf-8", text)
    },
    async writeImage(base64) {
      const image = electron.nativeImage.createFromBuffer(Buffer.from(base64, "base64"))
      const png = image.toPNG()
      if (usesWayland()) return copy("image/png", png)
      const blob = new Blob([new Uint8Array(png)], { type: "image/png" })
      await electron.clipboard.write([new electron.ClipboardItem({ "image/png": blob })])
    },
  }
}
