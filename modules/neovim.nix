{
  config,
  pkgs,
  ...
}:

let
  nvimConfigPath = "${config.home.homeDirectory}/neovim-config/nvim";
  nvimConfigYAPath = "${config.home.homeDirectory}/neovim-config-yet-another/nvim";
  errorMessage =
    { path, url }:
    ''
      Neovim config not found at ${path}.
      Please clone the repository ${url} from github.com as below(https):
      git clone ${url} ${path}
    '';
  setConfigPath =
    { path, url }:
    if builtins.pathExists path then
      {
        source = config.lib.file.mkOutOfStoreSymlink path;
        recursive = true;
      }
    else
      builtins.abort errorMessage {
        inherit path url;
      };
  nvimYetAnother = pkgs.writeShellScriptBin "yvim" ''
    export NVIM_APPNAME=nvim-ya
    exec ${config.programs.neovim.finalPackage}/bin/nvim "$@"
  '';
  libSkk = pkgs.libskk;
  # skk dict
  skkDictPath = "${libSkk}/share/skk/SKK-JISYO.L";
  # skk emoji dict ja
  skkEmojiDictJa = pkgs.fetchFromGitHub {
    owner = "ymrl";
    repo = "SKK-JISYO.emoji-ja";
    rev = "5b4df40f8ac71760816f1b2929f493505b463bd1";
    hash = "sha256-awUfIbKeFAB1NqrNPUohPJa+MLYe7TaUKkUW33lKmtc=";
  };
  skkEmojiDictJaPath = "${skkEmojiDictJa}/SKK-JISYO.emoji-ja.utf8";
  # skk emoji dict en
  skkEmojiDict = pkgs.fetchFromGitHub {
    owner = "uasi";
    repo = "skk-emoji-jisyo";
    rev = "18ff911d0dc445dbc8fbc4c5122874d08e56781b";
    hash = "sha256-y/AuoOCoCDkhhCwBm9dSUajeL3Q/N47GE1RBXNhj5F0=";
  };
  skkEmojiDictPath = "${skkEmojiDict}/SKK-JISYO.emoji.utf8";
in
{
  home.file.".config/nvim" = setConfigPath {
    path = nvimConfigPath;
    url = "https://github.com/aki-ph-chem/neovim-config.git";
  };
  home.file.".config/nvim-ya" = setConfigPath {
    path = nvimConfigYAPath;
    url = "https://github.com/aki-ph-chem/neovim-config-yet-another.git";
  };

  home.packages = [
    pkgs.libskk
    nvimYetAnother
  ];

  programs.neovim = {
    enable = true;
    viAlias = true;
    sideloadInitLua = true;

    extraWrapperArgs = [
      "--set"
      "SKK_JISYO_L_PATH"
      skkDictPath
      "--set"
      "SKK_JISYO_EMOJI_JA_PATH"
      skkEmojiDictJaPath
      "--set"
      "SKK_JISYO_EMOJI_PATH"
      skkEmojiDictPath
    ];

    extraPackages = [
      # Language Servers
      pkgs.gopls
      ## lua-language-server
      pkgs.lua-language-server
      ## Language server for Nix Language
      pkgs.nil
      ## ty(Language server & type checker for Python)
      pkgs.ty
      ## Language server for Tex(LaTex)
      pkgs.texlab
      ## Language server for Typst
      pkgs.tinymist
      ## Language server for Markdown
      pkgs.markdown-oxide
      ## CMake Language Servers
      # cmake-format 0.6.13's wheel is named cmakelang and fails
      # pythonMetadataCheckPhase; fixed upstream (remove after nixpkgs includes 49514c8).
      (pkgs.cmake-language-server.override {
        cmake-format = pkgs.cmake-format.overridePythonAttrs (_: {
          dontCheckPythonMetadata = true;
        });
      })
      ## Language Servers for Python
      pkgs.pyright
      ## Language server for TypeScript & JavaScript
      pkgs.typescript-language-server
      ## HTML/CSS/JSON/ESLint language servers extracted from vscode.
      pkgs.vscode-langservers-extracted

      # fromatter
      ## emf-langserver
      pkgs.efm-langserver
      ## fomatter for Lua
      pkgs.stylua
      ## formatter for json
      pkgs.jq
      ## fomatter for Nix Language
      pkgs.nixfmt
      ## fromatter for Python
      pkgs.ruff

      # others
      ## tree-sitter
      pkgs.tree-sitter
      ## for denops
      pkgs.deno
    ];
  };
}
