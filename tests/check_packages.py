from pathlib import Path, PurePosixPath
import tarfile
import json

root = Path(__file__).resolve().parents[1]
for pkg in sorted((root / 'dist').glob('*.ipk')):
	with tarfile.open(pkg) as t:
		with tarfile.open(fileobj=t.extractfile('./data.tar.gz')) as d:
			members = {str(PurePosixPath(m.name)): m for m in d.getmembers()}
			for name, m in members.items():
				assert '\\' not in m.name, (pkg, m.name)
				pp = PurePosixPath(name)
				assert '..' not in pp.parts and not pp.is_absolute()
				if not m.isfile():
					continue
				assert all(str(parent) in members for parent in pp.parents if str(parent) != '.'), (pkg, name)
				data = d.extractfile(m).read()
				if name.endswith('.json'):
					json.loads(data)
				if (
					'libexec/rpcd/' in name
					or name.endswith('maofan-run')
					or name.endswith('maofan-upgrade.sh')
					or '/uci-defaults/' in name
					or 'etc/init.d/' in name
				):
					assert m.mode == 0o755, (name, oct(m.mode))
					assert b'\r\n' not in data, (name, 'contains CRLF')
	print('OK', pkg.name)
