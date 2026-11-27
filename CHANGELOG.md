# Changelog

## [1.0.1] - 2026-11-27

### Lock Screen

- The lock-screen source installer now creates an isolated Python environment for ws-lyrics Studio and installs PySide6 into it.
- The Studio launcher uses that environment instead of relying on the system Python's packages.
- The first installation of Studio requires an internet connection to download PySide6 from PyPI.
