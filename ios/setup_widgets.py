#!/usr/bin/env python3
import re
import sys
from pathlib import Path

def main():
    pbx_path = Path("ios/Runner.xcodeproj/project.pbxproj")
    if not pbx_path.exists():
        print("Error: project.pbxproj not found at", pbx_path)
        sys.exit(1)

    content = pbx_path.read_text(encoding="utf-8")

    if "ArthaWidgets" in content:
        print("ArthaWidgets already configured in project.pbxproj.")
        return

    # Define IDs
    ID_BUILD_SWIFT = "780000012EC3CC0400C636F2"
    ID_BUILD_APPEX = "780000022EC3CC0400C636F2"
    ID_CONTAINER_PROXY = "780000032EC3CC0400C636F2"
    ID_EMBED_PHASE = "780000042EC3CC0400C636F2"
    ID_FILE_APPEX = "780000052EC3CC0400C636F2"
    ID_FILE_SWIFT = "780000062EC3CC0400C636F2"
    ID_FILE_PLIST = "780000072EC3CC0400C636F2"
    ID_FILE_ENTITLEMENTS = "780000082EC3CC0400C636F2"
    ID_FRAMEWORKS_PHASE = "780000092EC3CC0400C636F2"
    ID_GROUP = "7800000A2EC3CC0400C636F2"
    ID_NATIVE_TARGET = "7800000B2EC3CC0400C636F2"
    ID_RESOURCES_PHASE = "7800000C2EC3CC0400C636F2"
    ID_SOURCES_PHASE = "7800000D2EC3CC0400C636F2"
    ID_TARGET_DEP = "7800000E2EC3CC0400C636F2"
    ID_CONFIG_DEBUG = "7800000F2EC3CC0400C636F2"
    ID_CONFIG_RELEASE = "780000102EC3CC0400C636F2"
    ID_CONFIG_PROFILE = "780000112EC3CC0400C636F2"
    ID_CONFIG_LIST = "780000122EC3CC0400C636F2"

    # 1. PBXBuildFile
    build_files = f"""\
\t\t{ID_BUILD_SWIFT} /* ArthaWidgets.swift in Sources */ = {{isa = PBXBuildFile; fileRef = {ID_FILE_SWIFT} /* ArthaWidgets.swift */; }};
\t\t{ID_BUILD_APPEX} /* ArthaWidgets.appex in Embed Foundation Extensions */ = {{isa = PBXBuildFile; fileRef = {ID_FILE_APPEX} /* ArthaWidgets.appex */; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }};
"""
    content = re.sub(r"(/\* Begin PBXBuildFile section \*/\n)", r"\1" + build_files, content)

    # 2. PBXContainerItemProxy
    proxy = f"""\
\t\t{ID_CONTAINER_PROXY} /* PBXContainerItemProxy */ = {{
\t\t\tisa = PBXContainerItemProxy;
\t\t\tcontainerPortal = 97C146E61CF9000F007C117D /* Project object */;
\t\t\tproxyType = 1;
\t\t\tremoteGlobalIDString = {ID_NATIVE_TARGET};
\t\t\tremoteInfo = ArthaWidgets;
\t\t}};
"""
    content = re.sub(r"(/\* Begin PBXContainerItemProxy section \*/\n)", r"\1" + proxy, content)

    # 3. PBXCopyFilesBuildPhase (Embed Foundation Extensions)
    embed_phase = f"""\
\t\t{ID_EMBED_PHASE} /* Embed Foundation Extensions */ = {{
\t\t\tisa = PBXCopyFilesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tdstPath = "";
\t\t\tdstSubfolderSpec = 13;
\t\t\tfiles = (
\t\t\t\t{ID_BUILD_APPEX} /* ArthaWidgets.appex in Embed Foundation Extensions */,
\t\t\t);
\t\t\tname = "Embed Foundation Extensions";
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
"""
    content = re.sub(r"(/\* Begin PBXCopyFilesBuildPhase section \*/\n)", r"\1" + embed_phase, content)

    # Also add ID_EMBED_PHASE to Runner target buildPhases
    content = re.sub(
        r"(97C146ED1CF9000F007C117D /\* Runner \*/ = \{[^}]+buildPhases = \()",
        r"\1\n\t\t\t\t" + ID_EMBED_PHASE + " /* Embed Foundation Extensions */,",
        content
    )

    # Also add ID_TARGET_DEP to Runner target dependencies
    content = re.sub(
        r"(97C146ED1CF9000F007C117D /\* Runner \*/ = \{[^}]+dependencies = \()",
        r"\1\n\t\t\t\t" + ID_TARGET_DEP + " /* PBXTargetDependency */,",
        content
    )

    # 4. PBXFileReference
    file_refs = f"""\
\t\t{ID_FILE_APPEX} /* ArthaWidgets.appex */ = {{isa = PBXFileReference; explicitFileType = wrapper.app-extension; includeInIndex = 0; path = ArthaWidgets.appex; sourceTree = BUILT_PRODUCTS_DIR; }};
\t\t{ID_FILE_SWIFT} /* ArthaWidgets.swift */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ArthaWidgets.swift; sourceTree = "<group>"; }};
\t\t{ID_FILE_PLIST} /* Info.plist */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = "<group>"; }};
\t\t{ID_FILE_ENTITLEMENTS} /* ArthaWidgets.entitlements */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.entitlements; path = ArthaWidgets.entitlements; sourceTree = "<group>"; }};
"""
    content = re.sub(r"(/\* Begin PBXFileReference section \*/\n)", r"\1" + file_refs, content)

    # 5. PBXFrameworksBuildPhase
    fw_phase = f"""\
\t\t{ID_FRAMEWORKS_PHASE} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
"""
    content = re.sub(r"(/\* Begin PBXFrameworksBuildPhase section \*/\n)", r"\1" + fw_phase, content)

    # 6. PBXGroup
    widget_group = f"""\
\t\t{ID_GROUP} /* ArthaWidgets */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{ID_FILE_SWIFT} /* ArthaWidgets.swift */,
\t\t\t\t{ID_FILE_PLIST} /* Info.plist */,
\t\t\t\t{ID_FILE_ENTITLEMENTS} /* ArthaWidgets.entitlements */,
\t\t\t);
\t\t\tpath = ArthaWidgets;
\t\t\tsourceTree = "<group>";
\t\t}};
"""
    content = re.sub(r"(/\* Begin PBXGroup section \*/\n)", r"\1" + widget_group, content)

    # Add ID_GROUP to main group children (97C146E51CF9000F007C117D)
    content = re.sub(
        r"(97C146E51CF9000F007C117D = \{[^}]+children = \()",
        r"\1\n\t\t\t\t" + ID_GROUP + " /* ArthaWidgets */,",
        content
    )

    # Add ID_FILE_APPEX to Products group children (97C146EF1CF9000F007C117D)
    content = re.sub(
        r"(97C146EF1CF9000F007C117D /\* Products \*/ = \{[^}]+children = \()",
        r"\1\n\t\t\t\t" + ID_FILE_APPEX + " /* ArthaWidgets.appex */,",
        content
    )

    # 7. PBXNativeTarget
    native_target = f"""\
\t\t{ID_NATIVE_TARGET} /* ArthaWidgets */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {ID_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "ArthaWidgets" */;
\t\t\tbuildPhases = (
\t\t\t\t{ID_SOURCES_PHASE} /* Sources */,
\t\t\t\t{ID_FRAMEWORKS_PHASE} /* Frameworks */,
\t\t\t\t{ID_RESOURCES_PHASE} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tname = ArthaWidgets;
\t\t\tproductName = ArthaWidgets;
\t\t\tproductReference = {ID_FILE_APPEX} /* ArthaWidgets.appex */;
\t\t\tproductType = "com.apple.product-type.app-extension";
\t\t}};
"""
    content = re.sub(r"(/\* Begin PBXNativeTarget section \*/\n)", r"\1" + native_target, content)

    # Add to PBXProject targets
    content = re.sub(
        r"(targets = \([^)]+97C146ED1CF9000F007C117D /\* Runner \*/,[^)]*)(\);)",
        r"\1\t\t\t\t" + ID_NATIVE_TARGET + r" /* ArthaWidgets */,\n\t\t\t\2",
        content
    )

    # Add to PBXProject TargetAttributes
    target_attrs = f"""\
\t\t\t\t\t{ID_NATIVE_TARGET} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 15.0;
\t\t\t\t\t\tDevelopmentTeam = A1B2C3D4E5;
\t\t\t\t\t\tProvisioningStyle = Manual;
\t\t\t\t\t}};
"""
    content = re.sub(r"(TargetAttributes = \{\n)", r"\1" + target_attrs, content)

    # 8. PBXResourcesBuildPhase
    res_phase = f"""\
\t\t{ID_RESOURCES_PHASE} /* Resources */ = {{
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
"""
    content = re.sub(r"(/\* Begin PBXResourcesBuildPhase section \*/\n)", r"\1" + res_phase, content)

    # 9. PBXSourcesBuildPhase
    src_phase = f"""\
\t\t{ID_SOURCES_PHASE} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t\t{ID_BUILD_SWIFT} /* ArthaWidgets.swift in Sources */,
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
"""
    content = re.sub(r"(/\* Begin PBXSourcesBuildPhase section \*/\n)", r"\1" + src_phase, content)

    # 10. PBXTargetDependency
    target_dep = f"""\
\t\t{ID_TARGET_DEP} /* PBXTargetDependency */ = {{
\t\t\tisa = PBXTargetDependency;
\t\t\ttarget = {ID_NATIVE_TARGET} /* ArthaWidgets */;
\t\t\ttargetProxy = {ID_CONTAINER_PROXY} /* PBXContainerItemProxy */;
\t\t}};
"""
    content = re.sub(r"(/\* Begin PBXTargetDependency section \*/\n)", r"\1" + target_dep, content)

    # 11. XCBuildConfiguration for ArthaWidgets
    build_settings_common = """\
\t\t\t\tCODE_SIGNING_ALLOWED = NO;
\t\t\t\tCODE_SIGNING_REQUIRED = NO;
\t\t\t\tCODE_SIGN_IDENTITY = "";
\t\t\t\tCODE_SIGN_STYLE = Manual;
\t\t\t\tCURRENT_PROJECT_VERSION = "$(FLUTTER_BUILD_NUMBER)";
\t\t\t\tDEVELOPMENT_TEAM = A1B2C3D4E5;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = ArthaWidgets/Info.plist;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 15.0;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t\t"@executable_path/../../Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = "$(FLUTTER_BUILD_NAME)";
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.artha.artha.ArthaWidgets;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSKIP_INSTALL = YES;
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = "1,2";
\t\t\t\tCODE_SIGN_ENTITLEMENTS = "ArthaWidgets/ArthaWidgets.entitlements";
"""

    xc_configs = f"""\
\t\t{ID_CONFIG_DEBUG} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
{build_settings_common}\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-Onone";
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{ID_CONFIG_RELEASE} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
{build_settings_common}\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-O";
\t\t\t}};
\t\t\tname = Release;
\t\t}};
\t\t{ID_CONFIG_PROFILE} /* Profile */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
{build_settings_common}\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-O";
\t\t\t}};
\t\t\tname = Profile;
\t\t}};
"""
    content = re.sub(r"(/\* Begin XCBuildConfiguration section \*/\n)", r"\1" + xc_configs, content)

    # 12. XCConfigurationList
    config_list = f"""\
\t\t{ID_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "ArthaWidgets" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{ID_CONFIG_DEBUG} /* Debug */,
\t\t\t\t{ID_CONFIG_RELEASE} /* Release */,
\t\t\t\t{ID_CONFIG_PROFILE} /* Profile */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
"""
    content = re.sub(r"(/\* Begin XCConfigurationList section \*/\n)", r"\1" + config_list, content)

    # Add CODE_SIGN_ENTITLEMENTS to Runner's build settings as well
    content = re.sub(
        r"(97C147061CF9000F007C117D /\* Debug \*/ = \{[^}]+buildSettings = \{)",
        r"\1\n\t\t\t\tCODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;",
        content
    )
    content = re.sub(
        r"(97C147071CF9000F007C117D /\* Release \*/ = \{[^}]+buildSettings = \{)",
        r"\1\n\t\t\t\tCODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;",
        content
    )
    content = re.sub(
        r"(249021D4217E4F4800AE95B9 /\* Profile \*/ = \{[^}]+buildSettings = \{)",
        r"\1\n\t\t\t\tCODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;",
        content
    )

    pbx_path.write_text(content, encoding="utf-8")
    print("Successfully configured ArthaWidgets in", pbx_path)

if __name__ == "__main__":
    main()
