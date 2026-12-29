# Delphi 7 project guidance

Target declared by the caller: Delphi 7/7.1 Win32. The compiler version has not been verified.

- Apply these compatibility rules only to Delphi 7 task paths in this project. Other languages retain their own instructions. This file grants no project access, compiler execution, installation, or operating-system permission.
- Preserve the original encoding, BOM, line endings, raw bytes, and PAS–DFM pairing. Do not introduce generics, anonymous methods, UnicodeString, or other unsupported Delphi features. Make the smallest relevant change and preserve existing behavior.
- For the declared task, the relevant available skill is {{SKILLS}}. Let the host select skills for the actual request; do not fetch or install missing skills automatically. A task-key suggestion is not evidence of skill loading.
- Compile only through the authorized Pascal MCP contract with separately approved inputs. Static findings do not prove compiler success or compatibility. Preserve failures and report what was actually tested.
- Confirm applicable parent and override instructions in the actual session. Creating this file does not prove that a host loaded it or that implicit skill activation occurred.
