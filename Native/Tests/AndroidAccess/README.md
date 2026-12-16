# Native scrolling checks

Run on a local debug emulator with Hafi installed and demo orders available. Use the same debug signing configuration as the app. From the Native directory, build and install the test package.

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

The runner navigates with the native activity actions and sends Android Back key events. It measures the bottom of the last rendered child against the scroll viewport, opens the keyboard in the listing editor and checks that the description is visible. It uses seeded records and the simulated payment decline path. Opening a chat can mark messages read. A passing run prints a list of visited screens and an instrumentation result code of -1.

Use a separate visual check for text wrapping, gesture interaction and system pickers. The geometry assertions do not measure animation performance or exercise external services.
