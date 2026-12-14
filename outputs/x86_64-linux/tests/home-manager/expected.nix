{ ... }:
let
  personal = {
    sshHasHomelabBlock = true;
    hasSecretLinks = true;
    hasSudoLink = false;
  };
  public = {
    sshHasHomelabBlock = false;
    hasSecretLinks = false;
    hasSudoLink = false;
  };
in
{
  apollo = personal // {
    hasSudoLink = true;
  };
  athena = personal;
  generic = public;
  hestia = public;
  hermes = personal;
}
