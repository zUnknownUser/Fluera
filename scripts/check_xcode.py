"""Verificação estrutural do projeto sem invocar Swift, Xcode ou o simulador."""

import json
import plistlib
import re
import subprocess
from pathlib import Path
from xml.etree import ElementTree

IOS = Path(__file__).resolve().parents[1] / "ios"
PROJECT = IOS / "Fluera.xcodeproj"


def require(condition, reason):
    if not condition:
        raise SystemExit(f"Falha na estrutura do projeto: {reason}")


def check():
    output = subprocess.check_output(
        ["plutil", "-convert", "json", "-o", "-", "--", str(PROJECT / "project.pbxproj")]
    )
    pbx = json.loads(output)
    objects = pbx["objects"]
    root = objects[pbx["rootObject"]]
    targets = {objects[key]["name"]: objects[key] for key in root["targets"]}
    require(set(targets) == {"Fluera", "FlueraTests"}, "targets inesperados")
    identifiers = set(re.findall(r'"([0-9A-F]{24})"', output.decode()))
    require(not identifiers.difference(objects), "referência PBX pendente")

    def collect(key, directory):
        item = objects[key]
        if item["isa"] == "PBXGroup":
            for child in item["children"]:
                collect(child, directory / item.get("path", ""))
        elif item["sourceTree"] == "<group>":
            file = directory / item["path"]
            require(file.is_file(), f"arquivo ausente em {file}")

    collect(root["mainGroup"], IOS)
    for item in [root, *targets.values()]:
        configs = objects[item["buildConfigurationList"]]["buildConfigurations"]
        require({objects[k]["name"] for k in configs} == {"Debug", "Release"}, "configurações")
    for name, target in targets.items():
        phases = [objects[p] for p in target["buildPhases"]]
        files = next(p["files"] for p in phases if p["isa"] == "PBXSourcesBuildPhase")
        registered = {objects[objects[f]["fileRef"]]["path"] for f in files}
        actual = {f.name for f in (IOS / name).glob("*.swift")}
        require(registered == actual and actual, f"fontes do target {name}")
        frameworks = next(p["files"] for p in phases if p["isa"] == "PBXFrameworksBuildPhase")
        linked = {objects[f]["productRef"] for f in frameworks}
        require(linked == set(target["packageProductDependencies"]), f"produtos de {name}")

    package = IOS / objects[root["packageReferences"][0]]["relativePath"]
    manifest = (package / "Package.swift").read_text(encoding="utf-8")
    for key in targets["Fluera"]["packageProductDependencies"]:
        name = objects[key]["productName"]
        require(f'.library(name: "{name}"' in manifest, f"produto {name} ausente")
        require(any((package / "Sources" / name).glob("*.swift")), f"fontes em {name}")

    configs = objects[targets["Fluera"]["buildConfigurationList"]]["buildConfigurations"]
    for key in configs:
        settings = objects[key]["buildSettings"]
        name = objects[key]["name"]
        values = plistlib.loads((IOS / settings["INFOPLIST_FILE"]).read_bytes())
        require(values["FlueraAPIBaseURL"] == f"$(FLUERA_{name.upper()}_API)", f"URL em {name}")
        if name == "Release":
            require("NSAppTransportSecurity" not in values, "exceção ATS em Release")
        require(not settings.get("CODE_SIGN_ENTITLEMENTS"), "entitlement não previsto")

    for name in ["Fluera", "FlueraIntegration"]:
        scheme = ElementTree.parse(PROJECT / "xcshareddata" / "xcschemes" / f"{name}.xcscheme")
        refs = scheme.findall(".//BuildableReference")
        for ref in refs:
            target = objects[ref.get("BlueprintIdentifier")]
            product = objects[target["productReference"]]
            require(target["name"] == ref.get("BlueprintName"), f"target do scheme {name}")
            require(product["path"] == ref.get("BuildableName"), f"produto do scheme {name}")
            require(ref.get("ReferencedContainer") == f"container:{PROJECT.name}", "container")
        require(scheme.find(".//TestableReference/BuildableReference") is not None, "XCTest")
        flag = scheme.find(".//EnvironmentVariable[@key='FLUERA_RUN_INTEGRATION']")
        active = flag is not None and flag.get("value") == "1" and flag.get("isEnabled") == "YES"
        require(active == (name == "FlueraIntegration"), f"rede do scheme {name}")
    print(f"OK: {len(objects)} objetos PBX, referências, targets, plists, pacote e schemes.")


if __name__ == "__main__":
    check()
