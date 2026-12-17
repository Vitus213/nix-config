{ lib, ... }:
let
  # models.list 优先于启动器的 ID 列表，必须保留整个网关目录。
  models = builtins.fromJSON (builtins.readFile ./agy-models.json);
  policy = {
    models.list = map (
      modelId:
      {
        inherit modelId;
      }
      // lib.optionalAttrs (modelId == "auto/glm-5.4") {
        maxTokens = 1000000;
        maxOutputTokens = 131072;
      }
    ) models;
  };
  path = "antigravity/admin_settings.json";
in
{
  environment.etc.${path}.text = builtins.toJSON policy;
}
