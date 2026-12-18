#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""根据 KugouIOS/*.swift 与 KugouWidget/*.swift 自动生成 KugouIOS.xcodeproj/project.pbxproj。
主 App target + 小组件扩展 target（桌面组件 / 灵动岛实时活动）。
新增/删除 Swift 文件后重新跑一次即可，不用手改 pbxproj。"""
import hashlib
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "KugouIOS")
WSRC = os.path.join(ROOT, "KugouWidget")
PROJ = os.path.join(ROOT, "KugouIOS.xcodeproj", "project.pbxproj")

BUNDLE_ID = "top.cunc.kugouios"
TARGET = "KugouIOS"

WIDGET = "KugouWidget"
WIDGET_BUNDLE_ID = "top.cunc.kugouios.widget"
# 这份数据契约两个 target 都要编译
SHARED_SWIFT = "LyricActivityAttributes.swift"


def oid(name: str) -> str:
    return hashlib.md5(name.encode("utf-8")).hexdigest()[:24].upper()


def main():
    # ---------- 主 App ----------
    swift = sorted(f for f in os.listdir(SRC) if f.endswith(".swift"))
    files = [("swift", f) for f in swift] + [("plist", "Info.plist")]
    if os.path.isdir(os.path.join(SRC, "Assets.xcassets")):
        files.append(("assets", "Assets.xcassets"))

    build_files, file_refs, group_children, source_entries, res_entries = [], [], [], [], []
    for kind, name in files:
        ref = oid("ref:" + name)
        ftype = {"swift": "sourcecode.swift",
                 "plist": "text.plist.xml",
                 "assets": "folder.assetcatalog"}[kind]
        file_refs.append(
            f"\t\t{ref} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {ftype}; path = {name}; sourceTree = \"<group>\"; }};"
        )
        group_children.append(f"\t\t\t\t{ref} /* {name} */,")
        if kind == "swift":
            bf = oid("build:" + name)
            build_files.append(
                f"\t\t{bf} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {ref} /* {name} */; }};"
            )
            source_entries.append(f"\t\t\t\t{bf} /* {name} in Sources */,")
        elif kind == "assets":
            bf = oid("build:" + name)
            build_files.append(
                f"\t\t{bf} /* {name} in Resources */ = {{isa = PBXBuildFile; fileRef = {ref} /* {name} */; }};"
            )
            res_entries.append(f"\t\t\t\t{bf} /* {name} in Resources */,")

    # ---------- 小组件扩展 ----------
    wswift = sorted(f for f in os.listdir(WSRC) if f.endswith(".swift"))
    w_build_files, w_file_refs, w_group_children, w_source_entries = [], [], [], []
    for name in wswift:
        ref = oid("wref:" + name)
        w_file_refs.append(
            f"\t\t{ref} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {name}; sourceTree = \"<group>\"; }};"
        )
        w_group_children.append(f"\t\t\t\t{ref} /* {name} */,")
        bf = oid("wbuild:" + name)
        w_build_files.append(
            f"\t\t{bf} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {ref} /* {name} */; }};"
        )
        w_source_entries.append(f"\t\t\t\t{bf} /* {name} in Sources */,")

    w_plist_ref = oid("wref:Info.plist")
    w_file_refs.append(
        f"\t\t{w_plist_ref} /* Info.plist */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = \"<group>\"; }};"
    )
    w_group_children.append(f"\t\t\t\t{w_plist_ref} /* Info.plist */,")

    # 主 App 也要编译共享的 ActivityAttributes
    shared_ref = oid("wref:" + SHARED_SWIFT)
    shared_bf = oid("build:shared:" + SHARED_SWIFT)
    build_files.append(
        f"\t\t{shared_bf} /* {SHARED_SWIFT} in Sources */ = {{isa = PBXBuildFile; fileRef = {shared_ref} /* {SHARED_SWIFT} */; }};"
    )
    source_entries.append(f"\t\t\t\t{shared_bf} /* {SHARED_SWIFT} in Sources */,")

    app_ref = oid("product:app")
    widget_ref = oid("product:widget")
    main_group = oid("group:main")
    src_group = oid("group:src")
    widget_group = oid("group:widget")
    prod_group = oid("group:products")
    target_id = oid("target")
    widget_target_id = oid("target:widget")
    project_id = oid("project")
    sources_phase = oid("phase:sources")
    frameworks_phase = oid("phase:frameworks")
    resources_phase = oid("phase:resources")
    embed_phase = oid("phase:embed")
    w_sources_phase = oid("phase:wsources")
    w_frameworks_phase = oid("phase:wframeworks")
    w_resources_phase = oid("phase:wresources")
    cfg_list_proj = oid("cfglist:project")
    cfg_list_target = oid("cfglist:target")
    cfg_list_widget = oid("cfglist:widget")
    cfg_proj_debug = oid("cfg:project:debug")
    cfg_proj_release = oid("cfg:project:release")
    cfg_target_debug = oid("cfg:target:debug")
    cfg_target_release = oid("cfg:target:release")
    cfg_widget_debug = oid("cfg:widget:debug")
    cfg_widget_release = oid("cfg:widget:release")
    proxy_id = oid("proxy:widget")
    dep_id = oid("dep:widget")
    embed_bf = oid("build:embed:widget")

    project_settings = """
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tCLANG_WARN_DOCUMENTATION_COMMENTS = YES;
\t\t\t\tCOPY_PHASE_STRIP = NO;
\t\t\t\tGCC_C_LANGUAGE_STANDARD = gnu17;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 16.1;
\t\t\t\tSDKROOT = iphoneos;
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = 1;
\t\t\t\tENABLE_USER_SCRIPT_SANDBOXING = NO;"""

    target_settings_common = f"""
\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 33;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = {TARGET}/Info.plist;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 0.4.28;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID};
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = NO;
\t\t\t\tTARGETED_DEVICE_FAMILY = 1;"""

    widget_settings = f"""
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 33;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = {WIDGET}/Info.plist;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t\t"@executable_path/../../Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 0.4.28;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = {WIDGET_BUNDLE_ID};
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSKIP_INSTALL = YES;
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = NO;
\t\t\t\tTARGETED_DEVICE_FAMILY = 1;"""

    out = f"""// !$*UTF8*$!
{{
\tarchiveVersion = 1;
\tclasses = {{
\t}};
\tobjectVersion = 56;
\tobjects = {{

/* Begin PBXBuildFile section */
{chr(10).join(build_files)}
{chr(10).join(w_build_files)}
\t\t{embed_bf} /* {WIDGET}.appex in Embed Foundation Extensions */ = {{isa = PBXBuildFile; fileRef = {widget_ref} /* {WIDGET}.appex */; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }};
/* End PBXBuildFile section */

/* Begin PBXContainerItemProxy section */
\t\t{proxy_id} /* PBXContainerItemProxy */ = {{
\t\t\tisa = PBXContainerItemProxy;
\t\t\tcontainerPortal = {project_id} /* Project object */;
\t\t\tproxyType = 1;
\t\t\tremoteGlobalIDString = {widget_target_id};
\t\t\tremoteInfo = {WIDGET};
\t\t}};
/* End PBXContainerItemProxy section */

/* Begin PBXCopyFilesBuildPhase section */
\t\t{embed_phase} /* Embed Foundation Extensions */ = {{
\t\t\tisa = PBXCopyFilesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tdstPath = "";
\t\t\tdstSubfolderSpec = 13;
\t\t\tfiles = (
\t\t\t\t{embed_bf} /* {WIDGET}.appex in Embed Foundation Extensions */,
\t\t\t);
\t\t\tname = "Embed Foundation Extensions";
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXCopyFilesBuildPhase section */

/* Begin PBXFileReference section */
\t\t{app_ref} /* {TARGET}.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = {TARGET}.app; sourceTree = BUILT_PRODUCTS_DIR; }};
\t\t{widget_ref} /* {WIDGET}.appex */ = {{isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; includeInIndex = 0; path = {WIDGET}.appex; sourceTree = BUILT_PRODUCTS_DIR; }};
{chr(10).join(file_refs)}
{chr(10).join(w_file_refs)}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
\t\t{frameworks_phase} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{w_frameworks_phase} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
\t\t{main_group} = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{src_group} /* {TARGET} */,
\t\t\t\t{widget_group} /* {WIDGET} */,
\t\t\t\t{prod_group} /* Products */,
\t\t\t);
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{src_group} /* {TARGET} */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{chr(10).join(group_children)}
\t\t\t);
\t\t\tpath = {TARGET};
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{widget_group} /* {WIDGET} */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{chr(10).join(w_group_children)}
\t\t\t);
\t\t\tpath = {WIDGET};
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{prod_group} /* Products */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{app_ref} /* {TARGET}.app */,
\t\t\t\t{widget_ref} /* {WIDGET}.appex */,
\t\t\t);
\t\t\tname = Products;
\t\t\tsourceTree = "<group>";
\t\t}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
\t\t{target_id} /* {TARGET} */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {cfg_list_target} /* Build configuration list for PBXNativeTarget "{TARGET}" */;
\t\t\tbuildPhases = (
\t\t\t\t{sources_phase} /* Sources */,
\t\t\t\t{frameworks_phase} /* Frameworks */,
\t\t\t\t{resources_phase} /* Resources */,
\t\t\t\t{embed_phase} /* Embed Foundation Extensions */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t\t{dep_id} /* PBXTargetDependency */,
\t\t\t);
\t\t\tname = {TARGET};
\t\t\tproductName = {TARGET};
\t\t\tproductReference = {app_ref} /* {TARGET}.app */;
\t\t\tproductType = "com.apple.product-type.application";
\t\t}};
\t\t{widget_target_id} /* {WIDGET} */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {cfg_list_widget} /* Build configuration list for PBXNativeTarget "{WIDGET}" */;
\t\t\tbuildPhases = (
\t\t\t\t{w_sources_phase} /* Sources */,
\t\t\t\t{w_frameworks_phase} /* Frameworks */,
\t\t\t\t{w_resources_phase} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tname = {WIDGET};
\t\t\tproductName = {WIDGET};
\t\t\tproductReference = {widget_ref} /* {WIDGET}.appex */;
\t\t\tproductType = "com.apple.product-type.app-extension";
\t\t}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
\t\t{project_id} /* Project object */ = {{
\t\t\tisa = PBXProject;
\t\t\tattributes = {{
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastSwiftUpdateCheck = 1500;
\t\t\t\tLastUpgradeCheck = 1500;
\t\t\t\tTargetAttributes = {{
\t\t\t\t\t{target_id} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 15.0;
\t\t\t\t\t}};
\t\t\t\t\t{widget_target_id} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 15.0;
\t\t\t\t\t}};
\t\t\t\t}};
\t\t\t}};
\t\t\tbuildConfigurationList = {cfg_list_proj} /* Build configuration list for PBXProject "{TARGET}" */;
\t\t\tcompatibilityVersion = "Xcode 14.0";
\t\t\tdevelopmentRegion = en;
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = (
\t\t\t\ten,
\t\t\t\tBase,
\t\t\t);
\t\t\tmainGroup = {main_group};
\t\t\tproductRefGroup = {prod_group} /* Products */;
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = (
\t\t\t\t{target_id} /* {TARGET} */,
\t\t\t\t{widget_target_id} /* {WIDGET} */,
\t\t\t);
\t\t}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
\t\t{resources_phase} /* Resources */ = {{
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{chr(10).join(res_entries)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{w_resources_phase} /* Resources */ = {{
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
\t\t{sources_phase} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{chr(10).join(source_entries)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{w_sources_phase} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{chr(10).join(w_source_entries)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXSourcesBuildPhase section */

/* Begin PBXTargetDependency section */
\t\t{dep_id} /* PBXTargetDependency */ = {{
\t\t\tisa = PBXTargetDependency;
\t\t\ttarget = {widget_target_id} /* {WIDGET} */;
\t\t\ttargetProxy = {proxy_id} /* PBXContainerItemProxy */;
\t\t}};
/* End PBXTargetDependency section */

/* Begin XCBuildConfiguration section */
\t\t{cfg_proj_debug} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{{project_settings}
\t\t\t\tDEBUG_INFORMATION_FORMAT = dwarf;
\t\t\t\tENABLE_TESTABILITY = YES;
\t\t\t\tGCC_OPTIMIZATION_LEVEL = 0;
\t\t\t\tONLY_ACTIVE_ARCH = YES;
\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;
\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-Onone";
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{cfg_proj_release} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{{project_settings}
\t\t\t\tDEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
\t\t\t\tSWIFT_COMPILATION_MODE = wholemodule;
\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-O";
\t\t\t\tVALIDATE_PRODUCT = YES;
\t\t\t}};
\t\t\tname = Release;
\t\t}};
\t\t{cfg_target_debug} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{{target_settings_common}
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{cfg_target_release} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{{target_settings_common}
\t\t\t}};
\t\t\tname = Release;
\t\t}};
\t\t{cfg_widget_debug} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{{widget_settings}
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{cfg_widget_release} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{{widget_settings}
\t\t\t}};
\t\t\tname = Release;
\t\t}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
\t\t{cfg_list_proj} /* Build configuration list for PBXProject "{TARGET}" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{cfg_proj_debug} /* Debug */,
\t\t\t\t{cfg_proj_release} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{cfg_list_target} /* Build configuration list for PBXNativeTarget "{TARGET}" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{cfg_target_debug} /* Debug */,
\t\t\t\t{cfg_target_release} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{cfg_list_widget} /* Build configuration list for PBXNativeTarget "{WIDGET}" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{cfg_widget_debug} /* Debug */,
\t\t\t\t{cfg_widget_release} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
/* End XCConfigurationList section */
\t}};
\trootObject = {project_id} /* Project object */;
}}
"""
    os.makedirs(os.path.dirname(PROJ), exist_ok=True)
    with open(PROJ, "w", encoding="utf-8", newline="\n") as f:
        f.write(out)
    print("wrote", PROJ)
    print("app files:", ", ".join(n for _, n in files))
    print("widget files:", ", ".join(wswift))


if __name__ == "__main__":
    main()
