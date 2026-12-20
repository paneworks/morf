-- morf's directory environment. Loaded when you `cd` here, unloaded when you leave.

oslo.direnv.nix_develop()
oslo.env.set("TOP_HEAD", oslo.sys.pwd())
oslo.env.unset("GITHUB_TOKEN")

oslo.env.set_alias("_b", "make build")
oslo.env.set_alias("_c", "make compile")
oslo.env.set_alias("_t", "make test")
oslo.env.set_alias("_v", "make verify")
