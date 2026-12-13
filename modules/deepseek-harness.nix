{
  config,
  pkgs,
  ...
}:
{
  home.packages = [
    pkgs.deepseek-harness
  ];
}
