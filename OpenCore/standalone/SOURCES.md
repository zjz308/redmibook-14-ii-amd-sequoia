# Upstream source and licensing

Bundled executables retain their upstream terms. Selected corresponding source archives accompany the release. The OpenCore configuration uses AMD Vanilla patches and machine-specific ACPI tables.

| Component | Source |
|---|---|
| OpenCore | https://github.com/acidanthera/OpenCorePkg/tree/6fe4d15cb66596d99d8cfedce69d8fc6dad71886 |
| Lilu | https://github.com/acidanthera/Lilu/tree/e4748cc081bf060302c7d3c44a643ce1d11b7e1d |
| VirtualSMC | https://github.com/acidanthera/VirtualSMC/tree/b15991dd87e36a102bf159ea56490e3126245590 |
| ForgedInvariant | https://github.com/ChefKissInc/ForgedInvariant/tree/b7aa5febf49e36440d8658ebee23fce7b818cce0 |
| AppleALC | https://github.com/acidanthera/AppleALC/tree/c44a22fb41876e9c19a93e89454e2efa18006735 |
| RestrictEvents | https://github.com/acidanthera/RestrictEvents/tree/3ff8491859606f95957c0cc1dcdf2233a0e1a459 |
| RTCMemoryFixup | https://github.com/acidanthera/RTCMemoryFixup/tree/828bb1342e01419247f3f1ac28a35abee78207c8 |
| BrightnessKeys | https://github.com/acidanthera/BrightnessKeys/tree/36820d11327f8aee859997c19f46e24d854ddee7 |
| VoodooPS2Controller | https://github.com/acidanthera/VoodooPS2/tree/bdbf80639936701337f4574bae8c3ea25bb8dd3d |
| VoodooI2C | https://github.com/VoodooI2C/VoodooI2C/tree/e3ac3ed207170c39db88d6a67a76cc9fd3a1895a |
| VoodooGPIO | https://github.com/VoodooI2C/VoodooGPIO/tree/733dc8063f5ef07288a7bc648fff5348df6d8f65 |
| VoodooI2CHID (VoodooI2C 2.9.1 satellite) | https://github.com/VoodooI2C/VoodooI2CHID/tree/a478fd605043989269584a73e23a15cc78994f5b |
| VoodooInput 1.1.6 | https://github.com/acidanthera/VoodooInput/tree/8a8ac2bd7f0c3a153e2e5e20340ab31a00459660 |
| AMD kernel patches (configuration) | https://github.com/AMD-OSX/AMD_Vanilla |

See the [EFI release assets](https://github.com/zjz308/redmibook-14-ii-amd-sequoia/releases/tag/efi-v1.1.0-preview) for the binary package and its selected corresponding-source archive. The binary ZIP includes upstream license notices. Component-specific terms still apply.

The [optional hardware manifest](UPSTREAM-ASSETS.json) records upstream download URLs, archive SHA-256 values and the kext names to extract. In the release ZIP the same manifest is in Extras. The expansion tool downloads these assets from their upstreams into a local EFI copy.
