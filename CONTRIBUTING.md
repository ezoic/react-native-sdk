# Contributing

Contributions are always welcome, no matter how large or small!

We want this community to be friendly and respectful to each other. Please follow it in all your interactions with the project. Before contributing, please read the [code of conduct](./CODE_OF_CONDUCT.md).

## Packages in this repo

- `@ezoic/react-native-sdk` (the repo root): the ads SDK.
- `@ezoic/react-native-cmp-sdk` (`cmp/`): the standalone CMP. It has no
  dependencies of its own; it uses the root's dev toolchain. Root `npm run
  typecheck`, `npm run lint` and `npm test` cover both packages.

Both are released together at the same version from one `vX.Y.Z` tag
(`.github/workflows/publish.yml`). Use npm and Node 24 (`.nvmrc`): `npm ci` at
the root, then `node scripts/fetch-ios-sdk.js --package cmp` for the CMP
package's iOS framework.

### Native SDK pins

- Android: `android/build.gradle` (`ezoic-ads-sdk`) and
  `cmp/android/build.gradle` (`ezoic-cmp-sdk`).
- iOS: `ezoic.iosSdk` in `package.json` (core, ads, CMP) and
  `cmp/package.json` (core, CMP): the native
  version and the sha256 of each bundled `-cocoapods` XCFramework zip from the
  `ezoic-swift-sdk-dist` GitHub release. After bumping `version`, fill the
  sha256s from the release:

  ```sh
  node scripts/fetch-ios-sdk.js --pin
  node scripts/fetch-ios-sdk.js --package cmp --pin
  ```

  `src/__tests__/packaging.test.ts` checks the two packages agree.

### Building an app with the packages

`scripts/smoke-app.sh <ads|cmp|both> <workdir> [android] [ios]` packs the
packages, creates a React Native app that installs them, builds it, and reports
how many copies of the native CMP the app contains, failing unless it is one.
`EZOIC_SMOKE_INCLUDE_CMP=false` sets `"ezoic": { "includeCmp": false }` in the
app's `package.json` and, with `ads`, expects no CMP at all (CI builds `ads`
both ways on Android and iOS). The script also checks Google's Meta adapter
(`GADMediationAdapterFacebook` in the iOS app binary, `FacebookMediationAdapter`
in the APK) is in the app with the ads package; `EZOIC_SMOKE_INCLUDE_META=false`
leaves Meta out (iOS: `"ezoic": { "includeMeta": false }`; Android: the
README's Gradle exclude) and expects no adapter. Google's InMobi adapter
(`GADMediationAdapterInMobi` / `InMobiMediationAdapter`) has no opt-out and must
be in every app with the ads package. For
unreleased native builds, set `EZOIC_IOS_SDK_ZIP_DIR` to a directory with the
`-cocoapods` zips and their `.sha256` files, and `EZOIC_SMOKE_MAVEN_LOCAL=1` to
resolve Android artifacts from the local Maven repository.

## Development workflow

This project is a monorepo managed using [Yarn workspaces](https://yarnpkg.com/features/workspaces). It contains the following packages:

- The library package in the root directory.
- An example app in the `example/` directory.

To get started with the project, make sure you have the correct version of [Node.js](https://nodejs.org/) installed. See the [`.nvmrc`](./.nvmrc) file for the version used in this project.

Run `yarn` in the root directory to install the required dependencies for each package:

```sh
yarn
```

> Since the project relies on Yarn workspaces, you cannot use [`npm`](https://github.com/npm/cli) for development without manually migrating.

The [example app](/example/) demonstrates usage of the library. You need to run it to test any changes you make.

It is configured to use the local version of the library, so any changes you make to the library's source code will be reflected in the example app. Changes to the library's JavaScript code will be reflected in the example app without a rebuild, but native code changes will require a rebuild of the example app.

If you want to use Android Studio or Xcode to edit the native code, you can open the `example/android` or `example/ios` directories respectively in those editors. To edit the Objective-C or Swift files, open `example/ios/ReactNativeSdkExample.xcworkspace` in Xcode and find the source files at `Pods > Development Pods > @ezoic/react-native-sdk`.

To edit the Java or Kotlin files, open `example/android` in Android studio and find the source files at `ezoic-react-native-sdk` under `Android`.

You can use various commands from the root directory to work with the project.

To start the packager:

```sh
yarn example start
```

To run the example app on Android:

```sh
yarn example android
```

To run the example app on iOS:

```sh
yarn example ios
```

To confirm that the app is running with the new architecture, you can check the Metro logs for a message like this:

```sh
Running "ReactNativeSdkExample" with {"fabric":true,"initialProps":{"concurrentRoot":true},"rootTag":1}
```

Note the `"fabric":true` and `"concurrentRoot":true` properties.

Make sure your code passes TypeScript:

```sh
yarn typecheck
```

To check for linting errors, run the following:

```sh
yarn lint
```

To fix formatting errors, run the following:

```sh
yarn lint --fix
```



### Scripts

The `package.json` file contains various scripts for common tasks:

- `yarn`: setup project by installing dependencies.
- `yarn typecheck`: type-check files with TypeScript.
  - `yarn lint`: lint files with [ESLint](https://eslint.org/).
    - `yarn example start`: start the Metro server for the example app.
- `yarn example android`: run the example app on Android.
- `yarn example ios`: run the example app on iOS.
  
### Sending a pull request

> **Working on your first pull request?** You can learn how from this _free_ series: [How to Contribute to an Open Source Project on GitHub](https://app.egghead.io/playlists/how-to-contribute-to-an-open-source-project-on-github).

When you're sending a pull request:

- Prefer small pull requests focused on one change.
- Verify that linters and tests are passing.
- Review the documentation to make sure it looks good.
- Follow the pull request template when opening a pull request.
- For pull requests that change the API or implementation, discuss with maintainers first by opening an issue.
