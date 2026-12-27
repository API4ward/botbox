# System software that this team needs on top, here sqlite3 for init.sh. It must begin with FROM botbox, and it cannot COPY files of the package.
FROM botbox
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends sqlite3 >/dev/null && rm -rf /var/lib/apt/lists/*
