{
  nu_scripts,
  ...
}:
{
  programs.nushell = {
    # load work aliases/secrets into the current shell scope.
    extraConfig = ''
      # Directories in this constant are searched by `use` and `source`.
      const NU_LIB_DIRS = $NU_LIB_DIRS ++ ['${nu_scripts}']

      # # -*- completion -*-
      use custom-completions/git/git-completions.nu *

      # -*- alias -*-
      use aliases/git/git-aliases.nu *
      use aliases/eza/eza-aliases.nu *
      use aliases/bat/bat-aliases.nu *
      use ${./aliases/gcloud.nu} *

      # -*- modules -*-
      # Keep argx namespaced so its `parse` command does not shadow Nushell's built-in `parse`.
      use modules/argx
      use modules/lg *
      # k8s/helm aliases, completions, 
      use modules/kubernetes *
      # a wrapper around the jc cli tool, convert cli outputs to nushell tables
      # use modules/jc
    '';
  };
}
