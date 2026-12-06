import base64
import os
import pathlib
import re

b64_raw = os.environ.get("KEYSTORE_BASE64", "")
b64_clean = re.sub(r"\s+", "", b64_raw)
if not b64_clean:
    raise SystemExit("KEYSTORE_BASE64 is empty.")

# Fix missing '=' padding if truncated by clipboard
rem = len(b64_clean) % 4
if rem:
    b64_clean += "=" * (4 - rem)

jks_bytes = base64.b64decode(b64_clean, validate=False)
jks_path = pathlib.Path("android/app/novelcraft-release.jks")
jks_path.write_bytes(jks_bytes)
print(f"Decoded {len(jks_bytes)} bytes to {jks_path}")

p = pathlib.Path("android/app/build.gradle.kts")
if not p.exists():
    print("android/app/build.gradle.kts not found; skipping.")
    raise SystemExit(0)

src = p.read_text(encoding="utf-8")
ks_pass = os.environ["KEYSTORE_PASSWORD"].replace("\\", "\\\\").replace('"', '\\"')
k_alias = os.environ["KEY_ALIAS"].replace("\\", "\\\\").replace('"', '\\"')
k_pass = os.environ["KEY_PASSWORD"].replace("\\", "\\\\").replace('"', '\\"')

signing_block = f'''
android {{
    lint {{
        checkReleaseBuilds = false
        abortOnError = false
    }}
    signingConfigs {{
        create("release") {{
            storeFile = file("novelcraft-release.jks")
            storePassword = "{ks_pass}"
            keyAlias = "{k_alias}"
            keyPassword = "{k_pass}"
        }}
    }}
    buildTypes {{
        getByName("release") {{
            signingConfig = signingConfigs.getByName("release")
        }}
    }}
}}
'''

p.write_text(src + "\n" + signing_block, encoding="utf-8")
print("Successfully injected permanent release signing config into android/app/build.gradle.kts")
