"""Erzeugt ein kleines, unverschlüsseltes Test-Backup im iOS-Format (für Tests ohne Gerät).
Aufruf: python3 tools/make_fake_backup.py <backups-ordner> [variante]"""
import hashlib, os, plistlib, sqlite3, sys, datetime

root, variant = sys.argv[1], (sys.argv[2] if len(sys.argv) > 2 else "1")
udid = "00008030-TEST000000000001"
d = os.path.join(root, udid)
os.makedirs(d, exist_ok=True)
plistlib.dump({"Device Name": "Test-iPhone", "Product Type": "iPhone14,5", "Product Version": "17.5",
               "Last Backup Date": datetime.datetime.now()}, open(os.path.join(d, "Info.plist"), "wb"))
plistlib.dump({"IsEncrypted": False}, open(os.path.join(d, "Manifest.plist"), "wb"))
files = [
    ("AppDomain-org.example.notes", "Documents/notes.txt", b"Einkaufsliste\n" + variant.encode()),
    ("AppDomain-org.example.notes", "Library/Preferences/prefs.plist", b"prefs"),
    ("AppDomain-org.example.game", "Documents/save.dat", b"level 3"),
    ("CameraRollDomain", "Media/DCIM/100APPLE/IMG_0001.JPG", b"\xff\xd8\xff fake jpeg"),
]
db_path = os.path.join(d, "Manifest.db")
if os.path.exists(db_path):
    os.remove(db_path)
db = sqlite3.connect(db_path)
db.execute("CREATE TABLE Files (fileID TEXT PRIMARY KEY, domain TEXT, relativePath TEXT, flags INTEGER, file BLOB)")
for dom, path, data in files:
    fid = hashlib.sha1(f"{dom}-{path}".encode()).hexdigest()
    os.makedirs(os.path.join(d, fid[:2]), exist_ok=True)
    open(os.path.join(d, fid[:2], fid), "wb").write(data)
    meta = plistlib.dumps({"$objects": ["$null", {"Size": len(data), "LastModified": 1700000000}]}, fmt=plistlib.FMT_BINARY)
    db.execute("INSERT INTO Files VALUES (?,?,?,?,?)", (fid, dom, path, 1, meta))
db.commit()
print(udid)
