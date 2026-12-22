from app import create_app


def test_health_endpoint(tmp_path, monkeypatch):
    monkeypatch.chdir(tmp_path)

    app = create_app()
    app.config["TESTING"] = True

    with app.test_client() as client:
        response = client.get("/health")

        assert response.status_code == 200
        assert response.get_json()["status"] == "ok"