# Release BasaltBar

1. Update the three-part version in `CFBundleShortVersionString` and increment `CFBundleVersion` in [Info.plist](../Info.plist).
2. Run `make test` and `make package` on macOS. Launch the packaged app, connect to a test server and verify both rates, the expert map and the slot details.
3. Merge to main and wait for the [CI build](https://github.com/Ryuchen/BasaltBar/actions/workflows/ci.yml) to pass. From a clean checkout of that commit, run the commands below.

```sh
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
git tag -a "v$version" -m "BasaltBar v$version"
git push origin "v$version"
```

The workflow checks the tag against the bundle version, runs the test suite, builds arm64 and x86_64, verifies the unpacked app and checks the ZIP digest on a separate release runner. Only tag pushes can publish. No Apple signing credentials are required for this ad-hoc signed package.

Verify the published assets in an empty directory with `gh release download --repo Ryuchen/BasaltBar --pattern '*.zip*'` followed by `shasum -a 256 -c *.sha256`. For a code change after publication, issue a new version.
