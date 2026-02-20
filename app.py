from flask import Flask, jsonify, request
from flask_cors import CORS
import requests
import sqlite3
import pandas as pd
import numpy as np
from datetime import datetime
from sklearn.ensemble import RandomForestRegressor, IsolationForest
import joblib
import os
import logging

# Set up logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

app = Flask(__name__)
CORS(app)

# =========================
# CONFIG
# =========================
# Use environment variables if available, otherwise fallback to defaults
OPENWEATHER_API_KEY = os.getenv("WEATHER_API_KEY", "58e7ebc1b7785a0ae5185177e39791dd")
CITY = "Chennai"

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DB_NAME = os.path.join(BASE_DIR, "weather.db")
MODEL_FILE = os.path.join(BASE_DIR, "weather_model.pkl")
ANOMALY_FILE = os.path.join(BASE_DIR, "anomaly_model.pkl")

# =========================
# DATABASE
# =========================
def init_db():
    try:
        conn = sqlite3.connect(DB_NAME)
        c = conn.cursor()
        c.execute("""
            CREATE TABLE IF NOT EXISTS weather (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                temperature REAL,
                humidity REAL,
                pressure REAL,
                wind_speed REAL,
                timestamp TEXT
            )
        """)
        conn.commit()
        conn.close()
        logger.info("Database initialized successfully.")
    except Exception as e:
        logger.error(f"Database initialization error: {e}")

init_db()

def save_weather(data):
    try:
        conn = sqlite3.connect(DB_NAME)
        c = conn.cursor()
        c.execute("""
            INSERT INTO weather (temperature, humidity, pressure, wind_speed, timestamp)
            VALUES (?, ?, ?, ?, ?)
        """, (
            data["temperature"],
            data["humidity"],
            data["pressure"],
            data["wind_speed"],
            datetime.now().isoformat()
        ))
        conn.commit()
        conn.close()
        logger.info("Weather data saved to database.")
        return True, None
    except Exception as e:
        error_msg = str(e)
        logger.error(f"Error saving to database: {error_msg}")
        return False, error_msg

# =========================
# WEATHER API
# =========================
def fetch_weather():
    try:
        url = (
            "https://api.openweathermap.org/data/2.5/weather"
            f"?q={CITY}&appid={OPENWEATHER_API_KEY}&units=metric"
        )
        response = requests.get(url, timeout=10)
        response.raise_for_status()
        data = response.json()

        # Robust check for required fields
        if "main" not in data or "wind" not in data:
            logger.error("Invalid response format from OpenWeather API")
            return None

        return {
            "temperature": data["main"].get("temp"),
            "humidity": data["main"].get("humidity"),
            "pressure": data["main"].get("pressure"),
            "wind_speed": data["wind"].get("speed"),
            "city": data.get("name", CITY)
        }
    except Exception as e:
        logger.error(f"Error fetching weather: {e}")
        return None

# =========================
# ROUTES
# =========================
@app.route("/")
def home():
    return jsonify({
        "status": "online",
        "message": "Weather ML API is active",
        "endpoints": [
            "/status",
            "/collect-weather",
            "/train",
            "/predict",
            "/anomaly"
        ]
    })

@app.route("/status")
def get_status():
    try:
        conn = sqlite3.connect(DB_NAME)
        count = conn.execute("SELECT COUNT(*) FROM weather").fetchone()[0]
        conn.close()
        
        return jsonify({
            "database_records": count,
            "model_trained": os.path.exists(MODEL_FILE),
            "anomaly_model_trained": os.path.exists(ANOMALY_FILE),
            "city": CITY
        })
    except Exception as e:
        return jsonify({"error": str(e)}), 500

@app.route("/collect-weather")
def collect_weather():
    weather = fetch_weather()
    if weather:
        success, error = save_weather(weather)
        if success:
            return jsonify({
                "message": "Weather data collected and saved successfully",
                "data": weather
            })
        return jsonify({"error": "Failed to save data to database", "details": error}), 500
    return jsonify({"error": "Failed to fetch weather data from API"}), 500


@app.route("/train")
def train_models():
    try:
        conn = sqlite3.connect(DB_NAME)
        df = pd.read_sql("SELECT * FROM weather", conn)
        conn.close()

        if len(df) < 5:
            return jsonify({
                "error": f"Insufficient data for training. Need at least 5 records, currently have {len(df)}.",
                "records_found": len(df)
            }), 400

        # Features: Humidity, Pressure, Wind Speed -> Target: Temperature
        X = df[["humidity", "pressure", "wind_speed"]]
        y = df["temperature"]

        # Train Regressor for temperature prediction
        model = RandomForestRegressor(n_estimators=100, random_state=42)
        model.fit(X, y)
        joblib.dump(model, MODEL_FILE)

        # Train Isolation Forest for anomaly detection
        anomaly_model = IsolationForest(contamination=0.1, random_state=42)
        anomaly_model.fit(X)
        joblib.dump(anomaly_model, ANOMALY_FILE)

        return jsonify({
            "message": "Models trained successfully",
            "records_used": len(df)
        })
    except Exception as e:
        logger.exception("Training failed")
        return jsonify({"error": str(e)}), 500

@app.route("/predict")
def predict_weather():
    if not os.path.exists(MODEL_FILE):
        return jsonify({"error": "Prediction model not found. Please train the model first."}), 404

    weather = fetch_weather()
    if not weather:
        return jsonify({"error": "Could not fetch current weather for prediction"}), 503

    try:
        model = joblib.load(MODEL_FILE)
        # Reshape for scikit-learn
        X = np.array([[weather["humidity"], weather["pressure"], weather["wind_speed"]]])
        prediction = model.predict(X)

        return jsonify({
            "location": weather.get("city", CITY),
            "current_inputs": {
                "humidity": weather["humidity"],
                "pressure": weather["pressure"],
                "wind_speed": weather["wind_speed"]
            },
            "predicted_temperature": round(float(prediction[0]), 2),
            "actual_temperature": weather["temperature"]
        })
    except Exception as e:
        logger.exception("Prediction failed")
        return jsonify({"error": str(e)}), 500

@app.route("/anomaly")
def detect_anomaly():
    if not os.path.exists(ANOMALY_FILE):
        return jsonify({"error": "Anomaly detection model not found. Please train the model first."}), 404

    weather = fetch_weather()
    if not weather:
        return jsonify({"error": "Could not fetch current weather for anomaly detection"}), 503

    try:
        anomaly_model = joblib.load(ANOMALY_FILE)
        X = np.array([[weather["humidity"], weather["pressure"], weather["wind_speed"]]])
        result = anomaly_model.predict(X)

        # -1 is anomaly, 1 is normal
        is_anomaly = result[0] == -1

        return jsonify({
            "location": weather.get("city", CITY),
            "is_anomaly": bool(is_anomaly),
            "status": "Anomaly Detected" if is_anomaly else "Normal Weather Pattern",
            "current_stats": weather
        })
    except Exception as e:
        logger.exception("Anomaly detection failed")
        return jsonify({"error": str(e)}), 500

@app.route("/forecast")
def forecast_weather():
    if not os.path.exists(MODEL_FILE):
        return jsonify({"error": "Forecasting model not found. Please train the model first."}), 404

    weather = fetch_weather()
    if not weather:
        return jsonify({"error": "Could not fetch current weather for forecasting"}), 503

    try:
        model = joblib.load(MODEL_FILE)
        forecasts = []
        
        # Current data for starting point
        h = weather["humidity"]
        p = weather["pressure"]
        w = weather["wind_speed"]
        
        current_time = datetime.now()
        
        # Predict for next 7 days
        for i in range(1, 8):
            # Simulate daily shifts
            h_shift = np.random.uniform(-5, 5)
            p_shift = np.random.uniform(-1, 1)
            w_shift = np.random.uniform(-0.5, 0.5)
            
            h = max(0, min(100, h + h_shift))
            p += p_shift
            w = max(0, w + w_shift)
            
            X = np.array([[h, p, w]])
            pred_temp = model.predict(X)[0]
            
            # Create date for each of the next 7 days
            from datetime import timedelta
            forecast_date = current_time + timedelta(days=i)
            
            forecasts.append({
                "date": forecast_date.strftime("%b %d"),
                "day": forecast_date.strftime("%a"),
                "time": "12:00 PM", # Predicting for midday each day
                "predicted_temp": round(float(pred_temp), 2),
                "simulated_humidity": round(h, 1),
                "simulated_pressure": round(p, 1)
            })

        return jsonify({
            "location": weather.get("city", CITY),
            "current_temp": weather["temperature"],
            "forecast_period": "7-Day Datewise Forecast",
            "forecasts": forecasts
        })
    except Exception as e:
        logger.exception("Forecasting failed")
        return jsonify({"error": str(e)}), 500


# =========================
# RUN
# =========================

if __name__ == "__main__":
    # Ensure port is an integer
    port = int(os.environ.get("PORT", 5000))
    app.run(debug=True, host='0.0.0.0', port=port)

