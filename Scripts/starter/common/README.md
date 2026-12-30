## Build and test

Run these from this folder in `bash`; in another shell, such as `zsh`, type `bash` first. `ZINDARI` is the Zindari
checkout that `Package.swift` also refers to. Its `README.md` names the toolchain to install.

```sh
ZINDARI=ZINDARI_CHECKOUT
source "$ZINDARI/Scripts/toolchain.sh"
swift test
"$ZINDARI/Scripts/build-web.sh" . WEB_PRODUCT
```
