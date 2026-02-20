import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() {
  runApp(const WeatherApp());
}

class WeatherApp extends StatelessWidget {
  const WeatherApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Weather Forecast ML',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: Brightness.dark,
        ),
        textTheme: const TextTheme(
          headlineMedium: TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
          bodyLarge: TextStyle(fontSize: 16),
        ),
      ),
      home: const WeatherHome(),
    );
  }
}

class WeatherHome extends StatefulWidget {
  const WeatherHome({super.key});

  @override
  State<WeatherHome> createState() => _WeatherHomeState();
}

class _WeatherHomeState extends State<WeatherHome> {
  // Use 10.0.2.2 for Android Emulator, 127.0.0.1 for Web/Desktop
  final String baseUrl = "http://127.0.0.1:5000";

  String _message = "Ready to analyze weather patterns";
  dynamic _data;
  bool _isLoading = false;
  Map<String, dynamic>? _status;

  @override
  void initState() {
    super.initState();
    fetchStatus();
  }

  Future<void> fetchStatus() async {
    try {
      final res = await http.get(Uri.parse("$baseUrl/status"));
      if (res.statusCode == 200) {
        setState(() {
          _status = jsonDecode(res.body);
        });
      }
    } catch (e) {
      debugPrint("Status fetch failed: $e");
    }
  }

  Future<void> _handleAction(String endpoint, String loadingMsg) async {
    setState(() {
      _isLoading = true;
      _message = loadingMsg;
      _data = null;
    });

    try {
      final res = await http
          .get(Uri.parse("$baseUrl$endpoint"))
          .timeout(const Duration(seconds: 15));
      final decoded = jsonDecode(res.body);

      setState(() {
        if (res.statusCode >= 200 && res.statusCode < 300) {
          _message = decoded['message'] ?? "Action completed successfully";
          _data = decoded;
        } else {
          _message = "Error: ${decoded['error'] ?? 'Unknown error occurred'}";
          _data = decoded;
        }
      });
      fetchStatus(); // Update status after every action
    } catch (e) {
      setState(() {
        _message = "Connection failed. Ensure backend is running.";
        _data = {"error": e.toString()};
      });
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Weather Forecast ML"),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: fetchStatus),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Theme.of(context).colorScheme.surfaceContainerHighest,
              Theme.of(context).colorScheme.surface,
            ],
          ),
        ),
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 20),
                _buildStatusCard(),
                const SizedBox(height: 24),
                const Text(
                  "AI Operations",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _buildActionButton(
                      "Collect Data",
                      Icons.cloud_download,
                      () => _handleAction(
                        "/collect-weather",
                        "Fetching climate data...",
                      ),
                      color: Colors.blueAccent,
                    ),
                    _buildActionButton(
                      "Train Model",
                      Icons.model_training,
                      () =>
                          _handleAction("/train", "Training neural models..."),
                      color: Colors.orangeAccent,
                      enabled: (_status?['database_records'] ?? 0) >= 5,
                    ),
                    _buildActionButton(
                      "Predict Temp",
                      Icons.online_prediction,
                      () =>
                          _handleAction("/predict", "Generating prediction..."),
                      color: Colors.tealAccent,
                      enabled: _status?['model_trained'] ?? false,
                    ),
                    _buildActionButton(
                      "Anomaly Check",
                      Icons.radar,
                      () => _handleAction(
                        "/anomaly",
                        "Scanning for anomalies...",
                      ),
                      color: Colors.redAccent,
                      enabled: _status?['anomaly_model_trained'] ?? false,
                    ),
                    _buildActionButton(
                      "Future Forecast",
                      Icons.timeline,
                      () => _handleAction(
                        "/forecast",
                        "Calculating future trends...",
                      ),
                      color: Colors.purpleAccent,
                      enabled: _status?['model_trained'] ?? false,
                    ),
                  ],
                ),
                const SizedBox(height: 32),
                const Text(
                  "Terminal Output",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height:
                      480, // Fixed height to prevent overflow and provide enough space
                  child: _buildOutputConsole(),
                ),
                const SizedBox(height: 30),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusCard() {
    int records = _status?['database_records'] ?? 0;
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
              child: Icon(
                Icons.storage,
                color: Theme.of(context).colorScheme.onSecondaryContainer,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "System Status",
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    "Location: ${_status?['city'] ?? 'Connecting...'}",
                    style: TextStyle(color: Colors.grey.shade400),
                  ),
                  Text(
                    "$records records in database",
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: records < 5 ? Colors.orange : Colors.green,
                    ),
                  ),
                ],
              ),
            ),
            if (records < 5)
              const Tooltip(
                message: "Need 5 records to train",
                child: Icon(Icons.warning_amber_rounded, color: Colors.orange),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButton(
    String label,
    IconData icon,
    VoidCallback? onPressed, {
    Color? color,
    bool enabled = true,
  }) {
    return SizedBox(
      width: (MediaQuery.of(context).size.width / 2) - 30,
      child: ElevatedButton.icon(
        onPressed: enabled ? onPressed : null,
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 16),
          backgroundColor: color?.withOpacity(0.15),
          foregroundColor: color,
          disabledBackgroundColor: Colors.grey.withOpacity(0.05),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: color?.withOpacity(0.5) ?? Colors.transparent,
            ),
          ),
        ),
        icon: Icon(icon, size: 20),
        label: Text(label),
      ),
    );
  }

  Widget _buildOutputConsole() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      padding: const EdgeInsets.all(16),
      child:
          _isLoading
              ? const Center(child: CircularProgressIndicator())
              : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "> $_message",
                    style: const TextStyle(
                      fontFamily: 'Courier',
                      color: Colors.greenAccent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Divider(color: Colors.white10, height: 24),
                  if (_data != null && _data['forecasts'] != null)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "7-Day Datewise Forecast:",
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.purpleAccent,
                            ),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            height: 150,
                            child: ListView.builder(
                              scrollDirection: Axis.horizontal,
                              itemCount: (_data['forecasts'] as List).length,
                              itemBuilder: (context, index) {
                                final f = _data['forecasts'][index];
                                return Container(
                                  width: 110,
                                  margin: const EdgeInsets.only(right: 12),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        Colors.purple.withOpacity(0.1),
                                        Colors.blue.withOpacity(0.1),
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: Colors.white12),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        f['day'] ?? "",
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: Colors.purpleAccent,
                                        ),
                                      ),
                                      Text(
                                        f['date'] ?? "",
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      const Icon(
                                        Icons.wb_sunny_outlined,
                                        size: 28,
                                        color: Colors.orangeAccent,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        "${f['predicted_temp']}°C",
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 18,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 15),
                          const Text(
                            "Data Insight:",
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.tealAccent,
                            ),
                          ),
                          Text(
                            "Forecast for Chennai based on AI-simulated atmospheric trends for the next week.",
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (_data != null)
                    Expanded(
                      child: SingleChildScrollView(
                        child: Text(
                          const JsonEncoder.withIndent('  ').convert(_data),
                          style: const TextStyle(
                            fontFamily: 'Courier',
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
    );
  }
}
