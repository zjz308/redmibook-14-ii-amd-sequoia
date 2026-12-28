# Build notes

Sources are based on AMDMicrophone Continuity tag continuity-v1.0.0 (commit 8c1e1bb2546c2d66254d0398845d4a32c8af961b). License terms are in LICENSE. The included 1.0.1 Generic binary was built with Apple clang 17 and macOS SDK 15.5. Kernel headers and libkmod.a came from [MacKernelSDK](https://github.com/acidanthera/MacKernelSDK/tree/c41d877b64e7fd916bd271390bcdf30f7deb7b7a).

Build with the upstream Xcode target, these sources, x86_64, build deployment target 13.1, bundle ID com.stationk9.AMDMicrophoneContinuity, bundle version 1.0.1 and AMDMIC_PROFILE=0. Sign the built kext ad hoc. The extra kmod.c is used with Command Line Tools builds without Xcode's generated entry point. Update its version string to 1.0.1 and link the pinned SDK's x86_64 libkmod.a for a CLT build. Upstream IORegistry version labels may still say 1.0.0. Check loaded CFBundleVersion and AMDMicrophoneDCCutoffHz=20.

The deployment target is a build setting. The packaged installer targets the validated RedmiBook hardware on macOS Sequoia 15; it does not establish support on earlier releases. The release installer pins the released binary and metadata hashes. Review those pins before using a different build.
