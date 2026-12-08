import * as ResEdit from 'resedit';
import * as PELib from 'pe-library';
import fs from 'fs';
const [,, exePath, icoPath, version] = process.argv;
const exe = PELib.NtExecutable.from(fs.readFileSync(exePath));
const res = PELib.NtExecutableResource.from(exe);
const ico = ResEdit.Data.IconFile.from(fs.readFileSync(icoPath));
ResEdit.Resource.IconGroupEntry.replaceIconsForResource(res.entries, 1, 1033, ico.icons.map((i) => i.data));
const vi = ResEdit.Resource.VersionInfo.createEmpty();
const [a, b, c] = version.split('.').map(Number);
vi.setFileVersion(a, b, c, 0, 1033); vi.setProductVersion(a, b, c, 0, 1033);
vi.setStringValues({ lang: 1033, codepage: 1200 }, {
  FileDescription: 'OmniStay - Gestion hôtelière', ProductName: 'OmniStay', CompanyName: 'OmniStay',
  LegalCopyright: '© OmniStay', OriginalFilename: 'OmniStay.exe', InternalName: 'OmniStay',
  FileVersion: version, ProductVersion: version,
});
vi.outputToResourceEntries(res.entries);
res.outputResource(exe);
fs.writeFileSync(exePath, Buffer.from(exe.generate()));
console.log('resources ok');
