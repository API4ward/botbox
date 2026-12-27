# 这一组 bot 还需要的系统软件，这里是 init.sh 要用的 sqlite3。必须从 FROM botbox 开始；构建时看不到包里的文件，代码放 code/。
FROM botbox
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends sqlite3 >/dev/null && rm -rf /var/lib/apt/lists/*
