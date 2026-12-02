# Docker 使用说明

本文说明如何用 Docker 构建并运行本项目(Streamlit 应用),包括 `--env-file` 传入密钥、挂载账本、常见问题。
适用环境:Windows + WSL2(Ubuntu)+ Docker Engine,或任意装好 Docker 的 Linux / macOS。

## 1. 前置条件

- 已安装 Docker(`docker --version` 能输出版本号)
- 已克隆仓库并进入项目根目录(能看到 `Dockerfile`)
- Windows 用户:Docker 装在 WSL 里即可,**不需要 Docker Desktop**;以下命令都在 WSL 的 Ubuntu 终端里执行

## 2. 准备环境变量文件

密钥(API Key 等)**不能写死在命令行、Dockerfile 或代码里**,统一放在 `.env` 文件。

```bash
cp .env.example .env
# 然后编辑 .env,填入真实的 Key
```

`.env` 格式:每行一个 `KEY=value`,**不要加引号、不要有多余空格**。

本项目需要的变量是 `ZHIPU_API_KEY`(智谱 AI 的 Key),变量名必须一字不差,**请直接复制 `.env.example` 再填值,不要手写**:

```
ZHIPU_API_KEY=你的key
```

注意:

- `.env` 已加入 `.gitignore`,**不要提交**到仓库
- 仓库里只提交 `.env.example`(只有变量名,没有真实值)
- 没有 `.env`、缺少 Key 或变量名写错(比如写成 `API_KEY`),容器仍会正常启动、`docker ps` 仍显示 healthy,但页面侧边栏会显示 `ai_core:未就绪`,AI 功能不可用。**healthy 不代表 Key 配对了,请看第 7 节的侧边栏检查**

## 3. 构建镜像

```bash
docker build -t billing-assistant .
```

构建成功后 `docker images` 可看到 `billing-assistant`(约 865 MB)。

> 国内网络拉取基础镜像慢时,请先在 `/etc/docker/daemon.json` 配置 `registry-mirrors` 国内镜像源。

## 4. 运行容器

```bash
touch ledger.db

docker run -d --init \
  --name myapp \
  --env-file .env \
  -p 8501:8501 \
  -v "$(pwd)/ledger.db:/app/ledger.db" \
  billing-assistant
```

启动后浏览器访问 `http://localhost:8501`。

> 命令可以直接复制整段执行;如果手动输入,请写成一行(去掉行尾的 `\`)。

参数说明:

| 参数 | 作用 |
|---|---|
| `-d` | 后台运行 |
| `--init` | 用 tini 作为 1 号进程转发信号,推荐加上,可避免进程收不到信号被误杀(见第 9 节) |
| `--name myapp` | 容器名,方便后续管理 |
| `--env-file .env` | 从 `.env` 读取环境变量(见第 5 节) |
| `-p 8501:8501` | 端口映射 |
| `-v 宿主机文件:容器文件` | 挂载账本(见第 6 节) |

## 5. `--env-file` 用法

`--env-file .env` 会把文件里每行 `KEY=value` 作为环境变量传给容器,程序用 `os.getenv("KEY")` 读取。

- 好处:Key 不会出现在命令历史、镜像层或仓库里
- 修改 `.env` 后**必须重建容器**才会生效:

```bash
docker rm -f myapp
# 再执行第 4 节的 docker run
```

## 6. 挂载账本(数据持久化)

账本数据库路径在 `db.py` 里写死为代码同目录下的 `ledger.db`(容器内是 `/app/ledger.db`),不能通过环境变量修改,所以**挂载单个文件**:

```
-v "$(pwd)/ledger.db:/app/ledger.db"
```

要点:

- **运行前必须先 `touch ledger.db`**。宿主机文件不存在时,Docker 会把它创建成同名文件夹,程序会报错
- 账本文件实际保存在宿主机的 `ledger.db`,删除、重建容器不会影响它(已实测:记一笔账,`docker rm -f myapp` 后重新运行,账单明细里该记录仍在)
- 刚 `touch` 出来的 `ledger.db` 是空文件,程序启动后会自动建表,记第一笔账后才会有数据(已实测:删除旧账本、`touch` 空文件后启动,可以正常记账)
- 如果不挂载,账本只存在容器内部,刚启动时可能还没有 `/app/ledger.db`,记第一笔账后才会生成,且删除容器就会丢失
- 想备份或迁移:直接复制宿主机的 `ledger.db`
- 想从零开始(如换机器验收):删除 `ledger.db`,再 `touch ledger.db`,程序首次启动会自动建表

## 7. 验证是否健康

```bash
docker ps                          # STATUS 应显示 Up ... (healthy)
docker logs --tail 50 myapp        # 查看运行日志
```

浏览器打开 `http://localhost:8501`,检查:

- 页面能正常显示、能记账
- **侧边栏显示 `ai_core:已加载`**。如果显示 `ai_core:未就绪`,说明 Key 没读到,检查 `.env` 里是不是 `ZHIPU_API_KEY`,改完后重建容器(见第 5 节)

## 8. 常用命令

```bash
docker stop myapp        # 停止
docker start myapp       # 启动
docker restart myapp     # 重启
docker rm -f myapp       # 删除容器(不影响宿主机的 ledger.db)
docker logs -f myapp     # 实时看日志
```

## 9. 常见问题

**容器启动几秒就退出,日志里出现 `Stopping...`**

现象:`docker logs` 显示 Streamlit 已启动,随即打印 `Stopping...` 并退出,状态为 `Exited (0)`,配合 `--restart` 会反复重启。
可能原因(实测中未完全定位,按下列顺序排查):
1. WSL 空闲休眠,容器随之被停止(见下一条)
2. 宿主机 8501 端口被本地 Python / Streamlit 占用(`docker ps` 与 `netstat` 检查,或换端口 `-p 8502:8501`)
3. Streamlit 作为 1 号进程收到信号就退出,加 `--init` 可缓解(本项目最终采用的启动命令包含 `--init`)

**`permission denied ... /var/run/docker.sock`**

当前用户没有权限访问 Docker。可在命令前加 `sudo`,或用 `wsl -u root` 以 root 身份进入。

**WSL 空闲一段时间后容器停止**

WSL2 默认空闲约 60 秒会休眠。在 Windows 用户目录新建 `.wslconfig`:

```ini
[wsl2]
vmIdleTimeout=-1
```

然后在 PowerShell 执行 `wsl --shutdown`,重新进入 Ubuntu。

**挂载 `ledger.db` 后程序报错**

检查宿主机上 `ledger.db` 是不是文件(`ls -l ledger.db`)。如果被建成了文件夹,删掉(`rm -rf ledger.db`)后重新 `touch ledger.db`。

**其他启动失败**

```bash
docker update --restart=no myapp
docker logs --tail 50 myapp
docker inspect myapp --format '{{.State.ExitCode}}'
docker run -it --rm --env-file .env --entrypoint bash billing-assistant   # 进容器手动排查
```
