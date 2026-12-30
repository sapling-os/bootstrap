# Sapling Bootstrap

Scripts and sources that bootstrap Sapling from a small hex0 seed.

To run the boostrap:
```bash
./host/write_usb
```

## License

Copyright (C) 2026 The Sapling OS contributors

GPL-3.0-or-later, see [LICENSE](./LICENSE), except for files derived from other projects. Those keep the license of the project they come from:

| Files | License |
|---|---|
| `patches/musl-1.1.24/` | [MIT](LICENSES/MIT.txt) |
| `patches/pnut-*.diff` | [BSD-2-Clause](LICENSES/pnut-BSD-2-Clause.txt) |
| `patches/tinycc.diff` | LGPL-2.0-or-later ([version 2.1 text](LICENSES/tinycc-LGPL-2.1.txt)) |
| `patches/stage0-uefi-*.diff`, `patches/posix-runner.diff` | GPL-3.0-or-later |
| `patches/make-3.82.diff`, `stage1/make-config.h` | GPL-3.0-or-later |
| `stage1/{bash,coreutils,grep,sed}-config.h`, `stage1/bash-version.h` | GPL-2.0-or-later |

Downloaded sources listed in `sources.manifest` have their own licenses.
