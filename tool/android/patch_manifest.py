"""Idempotently configure Android self-update permissions and a narrow APK provider."""
from pathlib import Path
import xml.etree.ElementTree as ET
ns = 'http://schemas.android.com/apk/res/android'
ET.register_namespace('android', ns)
a = lambda s: '{' + ns + '}' + s
path = Path('android/app/src/main/AndroidManifest.xml')
tree = ET.parse(path)
root = tree.getroot()
for name in ('INTERNET', 'ACCESS_NETWORK_STATE', 'REQUEST_INSTALL_PACKAGES'):
    permission = 'android.permission.' + name
    if not any(el.get(a('name')) == permission for el in root.findall('uses-permission')):
        root.insert(0, ET.Element('uses-permission', {a('name'): permission}))
app = root.find('application')
assert app is not None
app.set(a('label'), 'Mindbug Training')
if not any(el.get(a('name')) == '.UpdateFileProvider' for el in app.findall('provider')):
    provider = ET.SubElement(app, 'provider', {
        a('name'): '.UpdateFileProvider', a('authorities'): '${applicationId}.updates',
        a('exported'): 'false', a('grantUriPermissions'): 'true'})
    ET.SubElement(provider, 'meta-data', {a('name'): 'android.support.FILE_PROVIDER_PATHS',
        a('resource'): '@xml/update_paths'})
tree.write(path, encoding='utf-8', xml_declaration=True)
xml = Path('android/app/src/main/res/xml/update_paths.xml')
xml.parent.mkdir(parents=True, exist_ok=True)
xml.write_text('<?xml version="1.0" encoding="utf-8"?>\n<paths xmlns:android="http://schemas.android.com/apk/res/android"><cache-path name="updates" path="updates/" /></paths>\n')
