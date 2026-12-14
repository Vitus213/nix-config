{ pkgs, ... }:
{
  # Squirrel Input Method
  home.file."Library/Rime" = {
    # Rime Ice input method data
    source = "${pkgs.rime-ice}/share/rime-data";
    recursive = true;
  };
  # Separate managed patch: do not force-replace an existing user customization.
  home.file."Library/Rime/default.custom.yaml".text = ''
    patch:
      __include: rime_ice_suggestion:/
      schema_list:
        - schema: double_pinyin_flypy
  '';
  # Align macOS Squirrel appearance with the Linux Catppuccin Mocha Pink theme.
  # Note: Squirrel color values use 0xBBGGRR / 0xAABBGGRR byte order.
  home.file."Library/Rime/squirrel.custom.yaml".text = ''
    patch:
      style:
        color_scheme: mocha_pink
        color_scheme_dark: mocha_pink
        inline_preedit: true
        candidate_list_layout: linear
        text_orientation: horizontal
        translucency: true
        corner_radius: 10
        hilited_corner_radius: 6
        border_height: 4
        border_width: 4
        line_spacing: 6
        spacing: 8
        font_face: "LXGW WenKai Screen"
        font_point: 14
        label_font_point: 11
        comment_font_point: 10
        candidate_format: "%c %@"
      preset_color_schemes:
        mocha_pink:
          name: "Mocha Pink"
          author: "vitus"
          color_space: srgb
          back_color: 0xe02e1e1e
          border_color: 0x24f4d6cd
          text_color: 0xf4d6cd
          hilited_text_color: 0xe7c2f5
          hilited_back_color: 0x443231
          candidate_text_color: 0xf4d6cd
          hilited_candidate_text_color: 0xe7c2f5
          hilited_candidate_back_color: 0x33e7c2f5
          label_color: 0x9c847f
          hilited_candidate_label_color: 0xb393b9
          comment_text_color: 0xb29993
          hilited_comment_text_color: 0xbea0c6
  '';
}
