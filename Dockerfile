# 个人记账与消费分析 AI 助手 —— 镜像定义
#
# 构建与运行：
#   docker build -t billing-assistant .
#   docker run --rm -p 8501:8501 -e ZHIPU_API_KEY=你的Key billing-assistant
#
# 数据持久化（可选）：db.py 把账本固定在 /app/ledger.db，
# 想把数据留在宿主机而不是随容器销毁，就挂载这个文件：
#   docker run --rm -p 8501:8501 -e ZHIPU_API_KEY=你的Key \
#              -v "$(pwd)/ledger.db:/app/ledger.db" billing-assistant
# （宿主机上需要先有一个空的 ledger.db 文件，或挂载一个目录到 /app 之外的方式）
#
# 没有 Key 也能启动：界面会进入演示数据模式，只是 AI 识别不可用。

# slim 版本体积小；3.12 与项目开发环境一致
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    STREAMLIT_SERVER_PORT=8501 \
    STREAMLIT_SERVER_ADDRESS=0.0.0.0 \
    STREAMLIT_SERVER_HEADLESS=true \
    STREAMLIT_BROWSER_GATHER_USAGE_STATS=false

WORKDIR /app

# 先只拷依赖清单，让 pip 层命中缓存：改代码不会重新装包
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# 再拷项目代码（.env / ledger.db / assets/uploads 由 .dockerignore 排除）
COPY . .

# assets/uploads 由 app.py 自动创建，这里显式建一次，避免权限问题
RUN mkdir -p /app/assets/uploads

EXPOSE 8501

# 健康检查：能访问 Streamlit 的健康端点就算容器正常
HEALTHCHECK --interval=30s --timeout=5s --start-period=25s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8501/_stcore/health', timeout=3)" || exit 1

# exec 形式启动，确保 Ctrl+C / docker stop 能干净退出
CMD ["python", "-m", "streamlit", "run", "app.py", \
     "--server.port=8501", \
     "--server.address=0.0.0.0", \
     "--server.headless=true"]