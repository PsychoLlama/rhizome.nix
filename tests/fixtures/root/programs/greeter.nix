{
  root,
  self,
  define,
  greeting,
  ...
}:

{
  hello = define.component { provides = [ (root.platform.said greeting) ]; };

  # A file reaches its own definitions through `self`.
  unit = define.group { includes = [ self.hello ]; };

  lib.shout = text: "${text}!";
}
