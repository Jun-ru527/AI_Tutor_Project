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

---

## 10. 实测记录（2026-12-03，Windows 11 + WSL2 Ubuntu 26.04 + Docker 29.1.3）

以下命令与输出均为本机实际执行结果，不是预期值。镜像基于当前 main 分支构建。

### 10.1 构建

```console
$ docker build -t billing-assistant:v1 .
Successfully built 90a887e8797a
Successfully tagged billing-assistant:v1
```

### 10.2 启动

```console
$ docker run -d --name acc --env-file .env -p 8501:8501 billing-assistant:v1
789e6a7160edbe02b82686108000b96901bb8f6d39fd402ace6ac3a33c566edc
```

### 10.3 容器状态

```console
$ docker ps
CONTAINER ID   IMAGE                    STATUS
789e6a7160ed   billing-assistant:v1     Up 6 seconds (healthy)
```

**看到 `(healthy)` 是关键**：Dockerfile 里写了 `HEALTHCHECK`，它每 30 秒请求一次
`http://127.0.0.1:8501/_stcore/health`。只有当容器内的 Streamlit 真的在响应时，
状态才会从 `starting` 变成 `healthy`，因此这条记录能证明「服务起来了」，
而不只是「进程还在」。健康检查在启动后约 12 秒内即转为 `healthy`。

### 10.4 镜像

```console
$ docker images billing-assistant
REPOSITORY           TAG   IMAGE ID       SIZE
billing-assistant    v1    90a887e8797a   866MB
billing-assistant    latest  129b502ac683   865MB
```

### 10.5 健康端点（容器内自测）

```console
$ docker exec acc python -c "import urllib.request;r=urllib.request.urlopen('http://127.0.0.1:8501/_stcore/health',timeout=5);print('HTTP',r.status,r.read().decode())"
HTTP 200 ok
```

### 10.6 容器日志

```console
$ docker logs acc
Uvicorn server started on 0.0.0.0:8501

  You can now view your Streamlit app in your browser.
  Local URL: http://localhost:8501
  Network URL: http://172.17.0.2:8501

  Detected WSL. Using poll-based file watching for better compatibility.
```

### 10.7 WSL 下的容器稳定性问题（已定位并解决）

**现象**：容器启动后显示 `Up ... (healthy)`，但把终端命令断开、等 30—60 秒再查，
容器变成 `Exited (0)`，日志最后一行是 `Stopping...`（Streamlit 收到 SIGTERM 的正常反应）。

**定位过程**（以下均为实测）：

| 测试 | 结果 |
| --- | --- |
| 同一段脚本里持续轮询 120 秒 | 容器全程 `running/healthy`，不退出 |
| 命令结束、连接断开 30 秒后再查 | `Exited (0)` |
| 同时检查 WSL 本身 | `up 8 minutes`，**没有休眠** |
| 加 `--init`（tini 作 PID 1） | 仍会退出，不是 PID 1 的问题 |

结论：**不是 WSL 空闲休眠，也不是镜像或信号转发的问题**——
是 `docker run -d` 启动的容器，其生命周期仍挂在发起命令的那个会话上，
会话一结束，容器就被连带停止。

**解决办法：让启动命令完全脱离会话。**

方式一（推荐，`docker create` + `docker start`）：

```bash
docker create --init --name acc --env-file .env -p 8501:8501 billing-assistant:v1
docker start acc
```

方式二（`setsid` 脱离会话）：

```bash
setsid nohup docker run --init --name acc --env-file .env -p 8501:8501 \
    billing-assistant:v1 </dev/null >/tmp/acc.log 2>&1 &
disown
```

**验证结果**（用上述方式启动后，断开连接再等 2 分钟）：

```console
$ uptime -p
up 11 minutes

$ docker ps
acc2  Up 2 minutes (healthy)
acc   Up 2 minutes (healthy)

$ curl -i http://localhost:8501/_stcore/health
HTTP 200 ok
```

容器稳定运行，端口可访问。

**建议**：在 WSL2 里启动容器时，统一使用第 10.2 节之外的「`docker create` + `docker start`」两条命令，
而不是直接 `docker run -d`，可避免会话断开导致容器被停。

### 10.8 其他注意事项

- **构建依据**：`Dockerfile` 为仓库 main 分支版本（`FROM python:3.13-slim`，非 root `appuser`，含 `HEALTHCHECK`）。
  早期分支里曾有一份 `python:3.12-slim` 的版本，已废弃，不作为基线。
- **端口占用**：若宿主机 8501 已被本地 Streamlit 进程占用，容器会启动失败。
  先确认 `docker ps` 无旧容器、宿主机端口空闲；也可改用 `-p 8502:8501`。
- **健康检查不等于 AI 可用**：`healthy` 只说明 Streamlit 端口在响应。
  要确认 Key 生效，需打开页面看侧边栏是否显示 `ai_core:已加载`（见第 7 节）。
- **`.wslconfig` 建议**：在 `C:\Users\<用户名>\.wslconfig` 中设置
  `[wsl2]` 段下 `vmIdleTimeout=-1`，可避免 WSL 因空闲挂起（虽然本项目的退出问题不是这个原因，
  但长时间不用时仍建议关掉，减少意外）。
