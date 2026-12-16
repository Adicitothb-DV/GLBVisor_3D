#!/usr/bin/env python3
"""Copia el codigo nativo del visor a android/ y parchea el Gradle generado.

La carpeta android/ la crea el workflow "Bootstrap Android" con flutter create
en un directorio temporal. Este script se ejecuta despues y es idempotente:
fija minSdk 26, sube compileSdk a 37, agrega Filament, noCompress y ProGuard.
"""

from __future__ import annotations

import pathlib
import re
import shutil
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
ANDROID = ROOT / "android"
OVERLAY = ROOT / "tool" / "android_overlay"
FILAMENT_VERSION = "1.81.2"


def fail(message: str) -> None:
    print(message, file=sys.stderr)
    sys.exit(1)


def copy_kotlin() -> None:
    """Copia el codigo principal y las pruebas unitarias de Kotlin."""
    source_root = OVERLAY / "app" / "src"
    if not source_root.is_dir():
        fail(f"No existe {source_root}")
    for source_set in ("main", "test"):
        source = source_root / source_set / "kotlin"
        if not source.is_dir():
            continue
        target_root = ANDROID / "app" / "src" / source_set / "kotlin"
        for path in sorted(source.rglob("*.kt")):
            target = target_root / path.relative_to(source)
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(path, target)
            print(f"copiado {target.relative_to(ROOT)}")


def copy_proguard() -> None:
    source = OVERLAY / "app" / "proguard-rules.pro"
    target = ANDROID / "app" / "proguard-rules.pro"
    shutil.copy2(source, target)
    print(f"copiado {target.relative_to(ROOT)}")


def copy_resources() -> None:
    """Copia recursos nativos necesarios para compartir capturas."""
    source_root = OVERLAY / "app" / "src" / "main" / "res"
    target_root = ANDROID / "app" / "src" / "main" / "res"
    for path in sorted(source_root.rglob("*")):
        if not path.is_file():
            continue
        target = target_root / path.relative_to(source_root)
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(path, target)
        print(f"copiado {target.relative_to(ROOT)}")


def find_gradle() -> pathlib.Path:
    for name in ("build.gradle.kts", "build.gradle"):
        candidate = ANDROID / "app" / name
        if candidate.exists():
            return candidate
    fail("No se encontro android/app/build.gradle(.kts). Ejecuta antes Bootstrap Android.")


def patch_gradle() -> None:
    path = find_gradle()
    text = path.read_text()
    kotlin_dsl = path.suffix == ".kts"

    # Filament 1.81 exige compileSdk 37. La plantilla de Flutter usa uno menor.
    if kotlin_dsl:
        text = re.sub(
            r"compileSdk\s*=\s*(?:flutter\.compileSdkVersion|\d+)",
            "compileSdk = 37",
            text,
        )
    else:
        text = re.sub(
            r"compileSdkVersion\s+(?:flutter\.compileSdkVersion|\d+)",
            "compileSdkVersion 37",
            text,
        )
    if "compileSdk = 37" not in text and "compileSdkVersion 37" not in text:
        fail(f"No se pudo fijar compileSdk 37 en {path}")

    # Flutter ya soporta minSdk 21 en la plantilla; el visor usa 26.
    if kotlin_dsl:
        text = re.sub(
            r"minSdk\s*=\s*(?:flutter\.minSdkVersion|\d+)",
            "minSdk = 26",
            text,
        )
    else:
        text = re.sub(
            r"minSdkVersion\s+(?:flutter\.minSdkVersion|\d+)",
            "minSdkVersion 26",
            text,
        )
        text = re.sub(r"minSdk\s+(?:flutter\.minSdkVersion|\d+)", "minSdk 26", text)
    if "minSdk = 26" not in text and "minSdkVersion 26" not in text and "minSdk 26" not in text:
        fail(f"No se pudo fijar minSdk 26 en {path}")

    release_block = re.search(r"release\s*\{", text)
    if release_block is None:
        fail(f"No se encontro buildTypes.release en {path}")
    if kotlin_dsl:
        release_rules = (
            ("isMinifyEnabled", "isMinifyEnabled = true"),
            ("isShrinkResources", "isShrinkResources = true"),
        )
    else:
        release_rules = (
            ("minifyEnabled", "minifyEnabled true"),
            ("shrinkResources", "shrinkResources true"),
        )
    line_start = text.rfind("\n", 0, release_block.start()) + 1
    release_indent = re.match(r"[ \t]*", text[line_start:]).group(0)
    closing = re.search(
        rf"(?m)^{re.escape(release_indent)}}}",
        text[release_block.end():],
    )
    if closing is None:
        fail(f"No se encontro el cierre de buildTypes.release en {path}")
    body_start = release_block.end()
    body_end = body_start + closing.start()
    release_body = text[body_start:body_end]
    for property_name, setting in release_rules:
        property_pattern = re.compile(
            rf"(?m)^([ \t]*){re.escape(property_name)}[ \t]*(?:=[ \t]*)?(?:true|false)[ \t]*$"
        )
        if property_pattern.search(release_body):
            release_body = property_pattern.sub(
                lambda match: f"{match.group(1)}{setting.strip()}",
                release_body,
            )
        else:
            release_body = (
                f"\n{release_indent}    {setting.strip()}\n" + release_body
            )
    text = text[:body_start] + release_body + text[body_end:]

    if "proguard-rules.pro" not in text:
        if kotlin_dsl:
            rules = (
                "\n            proguardFiles(\n"
                '                getDefaultProguardFile("proguard-android-optimize.txt"),\n'
                '                "proguard-rules.pro",\n'
                "            )\n"
            )
        else:
            rules = (
                "\n            proguardFiles getDefaultProguardFile("
                "'proguard-android-optimize.txt'), 'proguard-rules.pro'\n"
            )
        release_block = re.search(r"release\s*\{", text)
        if release_block is None:
            fail(f"No se encontro buildTypes.release en {path}")
        end = release_block.end()
        text = text[:end] + rules + text[end:]

    if "junit:junit:4.13.2" not in text:
        junit_dependency = (
            '\ndependencies { testImplementation("junit:junit:4.13.2") }\n'
            if kotlin_dsl
            else "\ndependencies { testImplementation 'junit:junit:4.13.2' }\n"
        )
        text = text.rstrip() + "\n" + junit_dependency

    if "filament-android" in text:
        path.write_text(text)
        print(f"{path.relative_to(ROOT)} ya tiene Filament")
        return

    android_block = re.search(r"android\s*\{", text)
    if android_block is None:
        fail(f"No se encontro el bloque android {{ }} en {path}")
    if kotlin_dsl:
        resources = (
            "\n    androidResources {\n"
            '        noCompress += listOf("glb", "ktx")\n'
            "    }\n"
        )
    else:
        resources = (
            "\n    androidResources {\n"
            "        noCompress += ['glb', 'ktx']\n"
            "    }\n"
        )
    end = android_block.end()
    text = text[:end] + resources + text[end:]

    dependencies = (
        "\ndependencies {\n"
        f'    implementation("com.google.android.filament:filament-android:{FILAMENT_VERSION}")\n'
        f'    implementation("com.google.android.filament:gltfio-android:{FILAMENT_VERSION}")\n'
        f'    implementation("com.google.android.filament:filament-utils-android:{FILAMENT_VERSION}")\n'
        "}\n"
    )
    text = text.rstrip() + "\n" + dependencies

    path.write_text(text)
    print(f"parcheado {path.relative_to(ROOT)} (Filament {FILAMENT_VERSION})")


MANIFEST_MARKER = "<!-- GLBVisor abrir con: no editar a mano -->"
FILE_PROVIDER_MARKER = "<!-- GLBVisor FileProvider: no editar a mano -->"


def patch_manifest() -> None:
    """Agrega los intent-filters de "Abrir con..." y fuerza singleTop."""
    path = ANDROID / "app" / "src" / "main" / "AndroidManifest.xml"
    if not path.exists():
        fail(f"No existe {path}")
    text = path.read_text()

    for launch_mode in re.findall(r'android:launchMode="([^"]*)"', text):
        text = text.replace(
            f'android:launchMode="{launch_mode}"',
            'android:launchMode="singleTop"',
        )

    if FILE_PROVIDER_MARKER not in text:
        provider = (
            f"\n        {FILE_PROVIDER_MARKER}\n"
            "        <provider\n"
            '            android:name="androidx.core.content.FileProvider"\n'
            '            android:authorities="${applicationId}.fileprovider"\n'
            '            android:exported="false"\n'
            '            android:grantUriPermissions="true">\n'
            "            <meta-data\n"
            '                android:name="android.support.FILE_PROVIDER_PATHS"\n'
            '                android:resource="@xml/file_paths" />\n'
            "        </provider>\n"
        )
        application_end = "    </application>"
        provider_index = text.find(application_end)
        if provider_index < 0:
            fail(f"No se encontro el cierre de application en {path}")
        text = text[:provider_index] + provider + text[provider_index:]

    if MANIFEST_MARKER in text:
        path.write_text(text)
        print(f"{path.relative_to(ROOT)} ya tiene los intent-filters")
        return

    filters = (
        f"\n            {MANIFEST_MARKER}\n"
        "            <intent-filter>\n"
        '                <action android:name="android.intent.action.VIEW" />\n'
        '                <category android:name="android.intent.category.DEFAULT" />\n'
        '                <category android:name="android.intent.category.BROWSABLE" />\n'
        "                <data\n"
        '                    android:scheme="content"\n'
        '                    android:mimeType="model/gltf-binary" />\n'
        "                <data\n"
        '                    android:scheme="file"\n'
        '                    android:mimeType="model/gltf-binary" />\n'
        "            </intent-filter>\n"
        "            <!-- Los gestores suelen marcar .glb como octet-stream.\n"
        "                 pathPattern con content:// es poco fiable; el selector\n"
        "                 interno es la via principal. host=\"*\" es necesario\n"
        "                 para que pathPattern se aplique. -->\n"
        "            <intent-filter>\n"
        '                <action android:name="android.intent.action.VIEW" />\n'
        '                <category android:name="android.intent.category.DEFAULT" />\n'
        '                <category android:name="android.intent.category.BROWSABLE" />\n'
        "                <data\n"
        '                    android:scheme="content"\n'
        '                    android:host="*"\n'
        '                    android:mimeType="application/octet-stream"\n'
        r'                    android:pathPattern=".*\.glb" />' "\n"
        "                <data\n"
        '                    android:scheme="file"\n'
        '                    android:host="*"\n'
        '                    android:mimeType="application/octet-stream"\n'
        r'                    android:pathPattern=".*\.glb" />' "\n"
        "            </intent-filter>\n"
        "        "
    )

    closing = "        </activity>"
    index = text.find(closing)
    if index < 0:
        fail(f"No se encontro el cierre de MainActivity en {path}")
    text = text[:index] + filters + text[index:]
    path.write_text(text)
    print(f"agregados intent-filters de VIEW a {path.relative_to(ROOT)}")


def unignore_gradle_wrapper() -> None:
    """Quita del .gitignore generado las lineas que bloquean el wrapper.

    La plantilla de Flutter ignora gradlew y gradlew.bat. El repo no tiene
    android/ hecho a mano, asi que CI necesita el wrapper versionado.
    """
    path = ANDROID / ".gitignore"
    if not path.exists():
        return
    blocked = {"gradlew", "gradlew.bat", "gradle-wrapper.jar"}
    kept = []
    for line in path.read_text().splitlines():
        stripped = line.strip().strip("/")
        if stripped in blocked:
            print(f"quito de {path.relative_to(ROOT)}: {line}")
            continue
        kept.append(line)
    new_text = "\n".join(kept) + "\n"
    if new_text != path.read_text():
        path.write_text(new_text)


def ensure_unit_test_support() -> None:
    """Agrega JUnit para las pruebas de Kotlin (conversion de argumentos)."""
    path = find_gradle()
    text = path.read_text()
    if "junit:junit" in text:
        return
    text = text.rstrip() + (
        "\ndependencies {\n"
        '    testImplementation("junit:junit:4.13.2")\n'
        "}\n"
    )
    path.write_text(text)
    print(f"agregado JUnit a {path.relative_to(ROOT)}")


def main() -> None:
    if not ANDROID.is_dir():
        fail("La carpeta android/ no existe. Ejecuta primero el workflow Bootstrap Android.")
    copy_kotlin()
    copy_proguard()
    copy_resources()
    patch_gradle()
    patch_manifest()
    ensure_unit_test_support()
    unignore_gradle_wrapper()


if __name__ == "__main__":
    main()
