{
  root,
  self,
  module,
  define,
  greeting,
  ...
}:

{
  hello = define.component { provides = [ (root.platform.said greeting) ]; };

  # A file reaches its own definitions through `self`.
  unit = define.group { includes = [ self.hello ]; };

  # Where the file is, as it was told.
  vars.module = module;

  lib.shout = text: "${text}!";
}
