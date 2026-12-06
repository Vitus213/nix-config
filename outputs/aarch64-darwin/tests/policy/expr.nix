{
  lib,
  outputs,
}:
let
  config = outputs.darwinConfigurations.artemis.config;
  # 读取全部 sshd 片段，不依赖片段文件名。
  sshdLines = lib.concatMap (snippet: lib.splitString "\n" snippet.text) (
    builtins.attrValues (
      lib.filterAttrs (name: _: lib.hasPrefix "ssh/sshd_config.d/" name) config.environment.etc
    )
  );
  directiveValues =
    directive:
    map builtins.head (
      lib.filter (m: m != null) (
        map (line: builtins.match "[ \t]*${directive}[ \t]+([^ \t]+)" line) sshdLines
      )
    );
in
{
  passwordAuthentication = directiveValues "PasswordAuthentication";
  keyboardInteractiveAuthentication = directiveValues "KbdInteractiveAuthentication";
}
