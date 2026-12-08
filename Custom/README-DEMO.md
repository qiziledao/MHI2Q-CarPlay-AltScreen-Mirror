# 示例文件说明 / Demo files

`passwords.csv` 和 `Shadowfile/shadow.txt` 来自上游 MIB2 Toolbox，是**演示用模板**，
不是任何车辆或账号的真实凭据：

- `Shadowfile/shadow.txt`：`privacy_shadow.sh` 会把车机的 shadow 文件替换成这个模板，
  用于重置 root 密码；其中的 hash 是公开的示例值。
- `passwords.csv`：`find_password.sh` 用来把 shadow 中的 hash 映射成可读密码的示例表，
  文件名里的 `test` 是占位值。

使用前请阅读对应脚本（`Toolbox/scripts/privacy_shadow.sh`、`find_password.sh`），
并按需替换为你自己的内容。不要把真实密码、真实车辆或账号凭据提交到本仓库。

---

The files `passwords.csv` and `Shadowfile/shadow.txt` are demo templates inherited
from the upstream MIB2 Toolbox. They are not credentials from any vehicle or
account. Replace them with your own values before use, and never commit real
passwords or account credentials to this repository.
