THEOS_DEVICE_IP = localhost
THEOS_DEVICE_PORT = 2222

TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e

INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = AppPro
AppPro_FILES = AppData/AppData.xm AppData/Classes/Controller/ADDataViewController.m AppData/Classes/Controller/DataSource/ADMainDataSource.m AppData/Classes/Controller/DataSource/ADMoreDataSource.m AppData/Classes/Controller/Cells/ADActionsBarView.m AppData/Classes/Controller/Cells/ADExpandableSectionHeaderView.m AppData/Classes/Controller/Cells/ADTitleSectionHeaderView.m AppData/Classes/Helpers/ADAppearance.m AppData/Classes/Helpers/ADHelper.m AppData/Classes/Helpers/ADSettings.m AppData/Classes/Model/ADAppData.m AppData/Classes/Presentation/ADDataPresentationAnimator.m AppData/Classes/Presentation/ADDataPresentationController.m AppData/Classes/Presentation/ADDataPresentationManager.m AppData/Classes/Controller/ADDowngradeViewController.m AppData/Classes/Controller/ADPreferenceBrowserViewController.m AppData/Classes/Tools/ADStoreClient.m AppData/Classes/Tools/ADZipArchive.m AppData/Classes/Tools/ADTCC.m AppData/Classes/Tools/ADTerminator.m AppData/Vendors/NRFileManager/NRFileManager.m AppData/Classes/Tools/ADIPAInstaller.m AppData/Classes/Tools/ADStoreInstaller.m AppData/Classes/Tools/ADRoothideManager.m AppData/Classes/Presentation/ADProgressHUD.m
AppPro_FRAMEWORKS = UIKit Foundation Security CoreLocation
AppPro_CFLAGS = -fobjc-arc -Os -Wno-deprecated-declarations -include AppData/AppData-Prefix.pch -IAppData -IAppData/Classes/Controller -IAppData/Classes/Controller/Cells -IAppData/Classes/Controller/DataSource -IAppData/Classes/Helpers -IAppData/Classes/Model -IAppData/Classes/Presentation -IAppData/Classes/Tools -IAppData/Vendors/NRFileManager
AppPro_PRIVATE_FRAMEWORKS =
AppPro_LDFLAGS = -lz -undefined dynamic_lookup -Wl,-dead_strip

BUNDLE_NAME = AppProPrefs
AppProPrefs_FILES = AppProPrefs/ADPreferencesController.m AppData/Classes/Helpers/ADSettings.m AppProPrefs/Classes/ADPrefsHelper.m AppProPrefs/Classes/Cells/ADHeaderTableViewCell.m AppProPrefs/Classes/Cells/ADSwitchTableViewCell.m AppProPrefs/Classes/Controllers/ADSelectListTableViewController.m AppProPrefs/Classes/Controllers/ADStoreSettingsViewController.m
AppProPrefs_FRAMEWORKS = UIKit Foundation
AppProPrefs_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -IAppData -IAppData/Classes/Helpers -IAppData/Classes/Model -IAppData/Classes/Tools -IAppData/Vendors/NRFileManager -IAppProPrefs -IAppProPrefs/Classes -IAppProPrefs/Classes/Cells -IAppProPrefs/Classes/Controllers
AppProPrefs_INSTALL_PATH = /Library/PreferenceBundles
AppProPrefs_RESOURCE_FILES = AppProPrefs/Info.plist AppProPrefs/icon.png AppProPrefs/icon@2x.png AppProPrefs/icon@3x.png
AppProPrefs_LDFLAGS = -undefined dynamic_lookup

include $(THEOS_MAKE_PATH)/tweak.mk
include $(THEOS_MAKE_PATH)/bundle.mk

after-install::
	install.exec "killall -9 SpringBoard"

subprojects += .
