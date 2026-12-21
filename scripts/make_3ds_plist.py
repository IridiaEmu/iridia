#!/usr/bin/env python3
# Writes DolphiniOS/Info-3DS.plist: the app's Info.plist plus the 3DS file types, so "Open in" and Files offer
# Iridia for 3DS games. Only the 3DS build (TUIST_IRIDIA3DS=1) uses it; run before tuist generate.
import plistlib, pathlib, sys

app = pathlib.Path(__file__).resolve().parent.parent / "Source/iOS/App/DolphiniOS"
info = plistlib.loads((app / "Info.plist").read_bytes())

UTI = "app.iridia.3ds-software"
EXTS = ["3ds", "cci", "zcci", "bcci", "cxi", "zcxi", "bcxi", "cia", "zcia", "bcia", "3dsx", "z3dsx"]

info.setdefault("UTImportedTypeDeclarations", []).append({
    "UTTypeIdentifier": UTI,
    "UTTypeDescription": "3DS Software",
    "UTTypeConformsTo": ["public.data"],
    "UTTypeTagSpecification": {"public.filename-extension": EXTS},
})
info["CFBundleDocumentTypes"].append({
    "CFBundleTypeName": "3DS Software",
    "CFBundleTypeRole": "Viewer",
    "LSHandlerRank": "Owner",
    "LSItemContentTypes": [UTI],
})

out = app / "Info-3DS.plist"
out.write_bytes(plistlib.dumps(info, sort_keys=False))
print(out)
