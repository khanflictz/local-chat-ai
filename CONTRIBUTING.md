# Contributing

1. `pip install -r requirements-dev.txt`
2. Before a pull request, run `ruff check . && ruff format --check .`, `bandit -q -c bandit.yaml -r engine scripts`, `python3 tests/test_engine.py`, `scripts/check_swift.sh` and `scripts/check_publish.sh`.
3. `swift format -i --configuration .swift-format app/*.swift` keeps the Swift code tidy.
4. The engine has to work with Python 3.9, because that is what Apple's command line tools bring.
5. Never add a real chat, a model file, or the address of a real computer.
