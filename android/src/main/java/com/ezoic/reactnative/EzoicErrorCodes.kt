package com.ezoic.reactnative

/**
 * Native `EzoicError.LoadInProgress` (1.28.0): `loadAd()` was called while the
 * view's previous load was still running. The running load continues and
 * reports its own result, so the view managers treat it as no event at all (no
 * onError to JS, no collapse, no teardown). Compared by code so the module
 * also builds against SDKs that predate the type.
 */
internal const val LOAD_IN_PROGRESS_CODE = 3007
