# Native scrolling checks

Run on a local debug emulator with the matching Hafi debug app installed. Use the same debug signing configuration as the app. From the Native directory, build and install the test package.

```sh
zsh Tests/AndroidAccess/build.zsh
adb -s emulator-5554 install -r .build/accessRunner/checks.apk
adb -s emulator-5554 shell am instrument -w bi.hafi.access/bi.hafi.nativepreview.AccessRunner
```

To exercise only the Android bottom bar, pass the navbar flag. This checks the tab destinations, TalkBack labels, hit areas, scroll position on reselect, viewport boundaries and response badge updates.

~~~sh
adb -s emulator-5554 shell am instrument -w -e navbar true bi.hafi.access/bi.hafi.nativepreview.AccessRunner
~~~

When the test returns from Sign Up to Sign In, sign in with the local demo account within two minutes. Leave the display and font settings unchanged during each run. Repeat at the sizes you want to cover.

Each run resets a separate `access-runner` preferences file before Hafi starts. Normal startup seeds fresh demo orders there. The full check opens a placed order in the seller's New tab and verifies the seller can decline it. Existing orders and read flags in the app's regular preferences stay intact, even if the runner stops early.

The runner navigates with the native activity actions and sends Android Back key events. It measures the bottom of the last rendered child against the scroll viewport, opens the keyboard in the listing editor and checks that the description is visible. It also checks the simulated payment decline path. A passing run prints a list of visited screens and an instrumentation result code of -1.

Use a separate visual check for text wrapping, gesture interaction and system pickers. The geometry assertions do not measure animation performance or exercise external services.

## Profile and account checks

Use the profiles run on a disposable emulator. It creates a temporary account, changes and removes both images with the crop dialog, publishes a shop, checks the public page, changes the password and signs back in during the deletion grace period.

~~~sh
adb -s emulator-5554 shell am instrument -w -e profiles true bi.hafi.access/bi.hafi.nativepreview.AccessRunner
~~~

Use the blockers run with the demo account. Sign in when the test returns to the sign-in screen. It checks the warning, cancel action, outstanding orders and debt, and navigation to Wallet and My Orders.

~~~sh
adb -s emulator-5554 shell am instrument -w -e blockers true bi.hafi.access/bi.hafi.nativepreview.AccessRunner
~~~
