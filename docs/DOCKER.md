# Docker 部署说明

> 本文件对应《记账助手·路线大纲》第三阶段的「镜像能起」要求。
> 写的人是汝晴（A 岗），Dockerfile 也在仓库根目录。

## 一、前置条件

1. 安装 **Docker Desktop**（Windows）
   - 下载：https://www.docker.com/products/docker-desktop
   - Windows 需要开启虚拟化（WSL2），安装后可能要重启
2. 确认装好：

   ```powershell
   docker --version
   docker info
   ```

## 二、构建镜像

在项目根目录执行：

```powershell
cd D:\AI_Tutor_Project
docker build -t billing-assistant .
```

预期最后一行类似：

```
Successfully tagged billing-assistant:latest
```

**构建耗时**：首次约 3-5 分钟（要下载 Python 基础镜像 + 装依赖）；之后改代码再构建只需几秒（依赖层有缓存）。

## 三、运行容器

### 3.1 带 Key 运行（真实 AI 识别）

```powershell
docker run --rm -p 8501:8501 -e ZHIPU_API_KEY=你的智谱Key billing-assistant
```

### 3.2 不带 Key 运行（演示数据模式）

```powershell
docker run --rm -p 8501:8501 billing-assistant
```

界面能正常打开，五个页签都能点，只是「说一句话记账」不可用（侧边栏显示「ai_core：未就绪」）。

### 3.3 数据持久化（可选）

`db.py` 把账本固定在容器内的 `/app/ledger.db`。想让数据留在宿主机、容器删了也不丢：

```powershell
# 先在宿主机建一个空文件
New-Item -ItemType File -Path .\ledger.db -Force

docker run --rm -p 8501:8501 `
  -e ZHIPU_API_KEY=你的智谱Key `
  -v "$(Get-Location)/ledger.db:/app/ledger.db" `
  billing-assistant
```

### 3.4 后台运行

```powershell
docker run -d --name billing -p 8501:8501 -e ZHIPU_API_KEY=你的智谱Key billing-assistant

# 看日志
docker logs -f billing

# 停止并删除
docker stop billing && docker rm billing
```

## 四、验证

1. 浏览器打开 **http://localhost:8501**
2. 侧边栏点「重置演示数据（清空后写入 16 笔）」
3. 依次点开五个页签，确认都有内容
4. 有 Key 时：输入「午饭 25」，应出现一张草稿卡

**容器健康状态检查**：

```powershell
docker ps
```

`STATUS` 列应该显示 `Up xxx (healthy)`。

## 五、常见问题

| 问题 | 原因 | 解决 |
| --- | --- | --- |
| `docker: command not found` | Docker 没装或没启动 | 启动 Docker Desktop，重开终端 |
| `port is already allocated` | 8501 端口被占用 | 换端口：`-p 8502:8501`，访问 8502 |
| 浏览器打不开 | 容器没起来 | `docker ps` 看状态，`docker logs 容器名` 看报错 |
| 侧边栏「ai_core：未就绪」 | 没传 `ZHIPU_API_KEY` | 重启容器时加 `-e ZHIPU_API_KEY=...` |
| 构建卡在 `pip install` | 网络慢 | 在 Dockerfile 里给 pip 加国内源（见下） |
| 中文乱码 | Windows 终端编码 | `chcp 65001` |

### 构建慢时加国内源

在 `Dockerfile` 的 `COPY requirements.txt .` 之后、`RUN pip install` 之前加：

```dockerfile
RUN pip config set global.index-url https://pypi.tuna.tsinghua.edu.cn/simple
```

## 六、镜像里有什么、没有什么

`.dockerignore` 已经排除了敏感和无关文件。

**进镜像**：
```
app.py / ai_core.py / db.py / prompts.py
requirements.txt
tests/            （评委可以在容器里跑测试）
tools/            （提示词调试脚本）
README.md / PROMPT_MODULE.md / TESTING.md
docs/screenshots/ （README 引用的界面图，保证容器里看 README 图片不 404）
.env.example      （只是模板，没有真实 Key）
```

**不进镜像**：
```
.env            ← 真实 API Key
ledger.db       ← 本地账本数据
assets/uploads/ ← 上传的小票
__pycache__/ .venv/ .git/ .idea/
```

镜像内源码 + 文档 + 截图合计约 **1.3 MB**（不含 Python 和依赖）。

## 七、镜像交付给队友

如果队友需要镜像文件（而不是自己构建）：

```powershell
# 导出
docker save -o billing-assistant.tar billing-assistant

# 队友导入
docker load -i billing-assistant.tar
```

> 导出的 tar 通常 300MB 左右，不要提交到 Git 仓库。

## 八、更新镜像

代码改动后重新构建：

```powershell
docker build -t billing-assistant .
```

依赖层有缓存，通常几秒到十几秒。跑起来验证后，把镜像重新导出给队友。

---

**维护人**：汝晴（A 岗）　**最后更新**：2026-11-26