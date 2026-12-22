import os
import socket
from flask import Flask, jsonify

app = Flask(__name__)


@app.route("/")
def home():
    return jsonify(
        mensaje=os.getenv("MENSAJE", "Hola desde mi app"),
        version=os.getenv("APP_VERSION", "1.0"),
        host=socket.gethostname(),
    )


@app.route("/health")
def health():
    return jsonify(status="ok")


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
