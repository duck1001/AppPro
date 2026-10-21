# App Pro

View and access the data of your apps by either swiping up on the icon or from the force touch menu.

**仅支持 iOS 15 – 16 RootHide 越狱** · 作者 Milkway

> 完整的开发思路、功能说明、实现细节与踩坑记录见 **[DEVELOPMENT.md](DEVELOPMENT.md)**。

## Build (roothide)

CI 只构建 roothide 方案：`THEOS_PACKAGE_SCHEME=roothide`，产物 `*_iphoneos-arm64e.deb`。

## Build

Requires [theos](https://github.com/theos/theos) with an iOS SDK:

```bash
make package FINALPACKAGE=1
```

The resulting deb lands in `packages/`.

## Install

```bash
make install THEOS_DEVICE_IP=<device> THEOS_DEVICE_PORT=<ssh port>
```

## Features

- View the app bundle version and size
- View and copy the app bundle identifier
- Edit the app icon name
- Clear or update the app badge count
- Check the app data/caches size and clear them
- Offload apps by uninstalling them and keeping data
- Reset apps permissions
- Access the app bundle & data containers
- Access the app container groups
- Open the AppStore page of the app

## Credits

Based on [AppData](https://github.com/FouadRaheb/AppData) by Fouad Raheb.
