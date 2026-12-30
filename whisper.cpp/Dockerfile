FROM ubuntu:24.04

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential cmake git curl ca-certificates \
    && rm -rf /var/lib/apt/lists/*

RUN git clone --depth 1 https://github.com/ggerganov/whisper.cpp.git /opt/whisper.cpp \
    && cmake -S /opt/whisper.cpp -B /opt/whisper.cpp/build \
        -DWHISPER_BUILD_SERVER=ON -DWHISPER_BUILD_EXAMPLES=OFF \
        -DWHISPER_BUILD_TESTS=OFF -DCMAKE_BUILD_TYPE=Release \
    && cmake --build /opt/whisper.cpp/build --config Release -j

WORKDIR /opt/whisper.cpp
EXPOSE 8081

CMD ["/bin/sh", "-c", "/opt/whisper.cpp/build/bin/whisper-server --host 0.0.0.0 --port 8081 --model /models/ggml-model.bin"]
