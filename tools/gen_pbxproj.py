#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""根据 KugouIOS/*.swift 与 Assets.xcassets 自动生成 KugouIOS.xcodeproj/project.pbxproj。
新增/删除 Swift 文件后重新跑一次即可，不用手改 pbxproj。"""
import hashlib
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "KugouIOS")
PROJ = os.path.join(ROOT, "KugouIOS.xcodeproj", "project.pbxproj")

BUNDLE_ID = "top.cunc.kugouios"
TARGET = "KugouIOS"

# 第三方 Swift Package：(仓库地址, 最低版本, 需要链接的产品名)
# 增删依赖只改这里，重新跑本脚本即可，不用手改 pbxproj。
PACKAGES = [
    ("https://github.com/kean/Nuke", "13.2.3", ["Nuke", "NukeUI"]),
    # 沉浸式改版：UIKit 细节掌控（tab bar 透明、sheet 圆角、ScrollView 参数）
    ("https://github.com/siteline/swiftui-introspect", "26.0.0", ["SwiftUIIntrospect"]),
    # 沉浸式改版：SwiftUI 动效库（数字变化、shimmer、渐变过渡）
    ("https://github.com/EmergeTools/Pow", "1.0.6", ["Pow"]),
]


def oid(name: str) -> str:
    return hashlib.md5(name.encode("utf-8")).hexdigest()[:24].upper()


def main():
    # 递归收集源码：目录即分组（App / Core / Design / Features / Resources）
    swift = []
    for base, _, names in os.walk(SRC):
        for n in names:
            if n.endswith(".swift"):
                swift.append(os.path.relpath(os.path.join(base, n), SRC).replace(os.sep, "/"))
    swift.sort()
    files = [("swift", f) for f in swift] + [("plist", "Resources/Info.plist")]
    if os.path.isdir(os.path.join(SRC, "Resources", "Assets.xcassets")):
        files.append(("assets", "Resources/Assets.xcassets"))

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

    app_ref = oid("product:app")
    main_group = oid("group:main")
    src_group = oid("group:src")
    prod_group = oid("group:products")
    target_id = oid("target")
    project_id = oid("project")
    sources_phase = oid("phase:sources")
    frameworks_phase = oid("phase:frameworks")
    resources_phase = oid("phase:resources")
    cfg_list_proj = oid("cfglist:project")
    cfg_list_target = oid("cfglist:target")
    cfg_proj_debug = oid("cfg:project:debug")
    cfg_proj_release = oid("cfg:project:release")
    cfg_target_debug = oid("cfg:target:debug")
    cfg_target_release = oid("cfg:target:release")

    # ---- Swift Package 引用（XCRemoteSwiftPackageReference / XCSwiftPackageProductDependency）----
    pkg_ref_section, pkg_product_section = [], []
    pkg_build_files, fw_entries, target_pkg_deps = [], [], []
    for url, version, products in PACKAGES:
        pkg_name = url.rstrip("/").split("/")[-1].removesuffix(".git")
        pid = oid("pkg:" + url)
        pkg_ref_section.append(
            f'\t\t{pid} /* XCRemoteSwiftPackageReference "{pkg_name}" */ = {{\n'
            f'\t\t\tisa = XCRemoteSwiftPackageReference;\n'
            f'\t\t\trepositoryURL = "{url}";\n'
            f'\t\t\trequirement = {{\n'
            f'\t\t\t\tkind = upToNextMajorVersion;\n'
            f'\t\t\t\tminimumVersion = {version};\n'
            f'\t\t\t}};\n'
            f'\t\t}};'
        )
        for product in products:
            prod_id = oid("pkgproduct:" + product)
            bf = oid("buildpkg:" + product)
            pkg_product_section.append(
                f'\t\t{prod_id} /* {product} */ = {{\n'
                f'\t\t\tisa = XCSwiftPackageProductDependency;\n'
                f'\t\t\tpackage = {pid} /* XCRemoteSwiftPackageReference "{pkg_name}" */;\n'
                f'\t\t\tproductName = {product};\n'
                f'\t\t}};'
            )
            pkg_build_files.append(
                f'\t\t{bf} /* {product} in Frameworks */ = {{isa = PBXBuildFile; productRef = {prod_id} /* {product} */; }};'
            )
            fw_entries.append(f'\t\t\t\t{bf} /* {product} in Frameworks */,')
            target_pkg_deps.append(f'\t\t\t\t{prod_id} /* {product} */,')

    pkg_build_section = ("\n" + chr(10).join(pkg_build_files)) if pkg_build_files else ""
    pkg_ref_block = ("\n/* Begin XCRemoteSwiftPackageReference section */\n" + chr(10).join(pkg_ref_section) +
                     "\n/* End XCRemoteSwiftPackageReference section */\n") if pkg_ref_section else ""
    pkg_product_block = ("\n/* Begin XCSwiftPackageProductDependency section */\n" + chr(10).join(pkg_product_section) +
                         "\n/* End XCSwiftPackageProductDependency section */\n") if pkg_product_section else ""
    target_pkg_block = ("\n\t\t\tpackageProductDependencies = (\n" + chr(10).join(target_pkg_deps) +
                        "\n\t\t\t);") if target_pkg_deps else ""
    project_pkg_block = ("\n\t\t\tpackageReferences = (\n" + chr(10).join(
        f'\t\t\t\t{oid("pkg:" + url)} /* XCRemoteSwiftPackageReference "{url.rstrip("/").split("/")[-1].removesuffix(".git")}" */,'
        for url, _, _ in PACKAGES) + "\n\t\t\t);") if PACKAGES else ""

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
\t\t\t\tCURRENT_PROJECT_VERSION = 57;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = {TARGET}/Resources/Info.plist;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 0.4.52;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID};
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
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
{chr(10).join(build_files)}{pkg_build_section}
/* End PBXBuildFile section */

/* Begin PBXFileReference section */
\t\t{app_ref} /* {TARGET}.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = {TARGET}.app; sourceTree = BUILT_PRODUCTS_DIR; }};
{chr(10).join(file_refs)}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
\t\t{frameworks_phase} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{chr(10).join(fw_entries)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
\t\t{main_group} = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{src_group} /* {TARGET} */,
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
\t\t{prod_group} /* Products */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{app_ref} /* {TARGET}.app */,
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
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tname = {TARGET};{target_pkg_block}
\t\t\tproductName = {TARGET};
\t\t\tproductReference = {app_ref} /* {TARGET}.app */;
\t\t\tproductType = "com.apple.product-type.application";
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
\t\t\tprojectRoot = "";{project_pkg_block}
\t\t\ttargets = (
\t\t\t\t{target_id} /* {TARGET} */,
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
/* End PBXSourcesBuildPhase section */
{pkg_ref_block}{pkg_product_block}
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


if __name__ == "__main__":
    main()
