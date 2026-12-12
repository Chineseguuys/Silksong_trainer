using System;
using System.Collections.Generic;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Threading;

namespace SilksongTrainer;

/// <summary>
/// Tiny HTTP/1.1 server bound to 127.0.0.1. A full web server is overkill here and
/// System.Net.HttpListener is not reliable inside Unity's Mono runtime.
/// </summary>
internal sealed class HttpApi
{
    private readonly int _port;
    private readonly Func<string> _state;

    private TcpListener _listener;
    private Thread _thread;
    private volatile bool _running;

    public HttpApi(int port, Func<string> state)
    {
        _port = port;
        _state = state;
    }

    public void Start()
    {
        _listener = new TcpListener(IPAddress.Loopback, _port);
        _listener.Start();
        _running = true;
        _thread = new Thread(Loop)
        {
            IsBackground = true,
            Name = "SilksongTrainerHttp"
        };
        _thread.Start();
    }

    public void Stop()
    {
        _running = false;
        try
        {
            _listener?.Stop();
        }
        catch
        {
            // ignored
        }
    }

    private void Loop()
    {
        while (_running)
        {
            TcpClient client;
            try
            {
                client = _listener.AcceptTcpClient();
            }
            catch
            {
                break;
            }

            try
            {
                HandleClient(client);
            }
            catch (Exception e)
            {
                TrainerPlugin.Log?.LogWarning("HTTP request failed: " + e.Message);
            }
            finally
            {
                try
                {
                    client.Close();
                }
                catch
                {
                    // ignored
                }
            }
        }
    }

    private void HandleClient(TcpClient client)
    {
        client.ReceiveTimeout = 3000;
        client.SendTimeout = 3000;

        NetworkStream stream = client.GetStream();
        var buffer = new byte[8192];
        int total = 0;
        while (total < buffer.Length)
        {
            int read = stream.Read(buffer, total, buffer.Length - total);
            if (read <= 0)
            {
                break;
            }

            total += read;
            string head = Encoding.ASCII.GetString(buffer, 0, total);
            if (head.Contains("\r\n\r\n"))
            {
                break;
            }
        }

        if (total == 0)
        {
            return;
        }

        string request = Encoding.ASCII.GetString(buffer, 0, total);
        string[] lines = request.Split(new[] { "\r\n" }, StringSplitOptions.None);
        string[] parts = lines[0].Split(' ');
        if (parts.Length < 2)
        {
            WriteResponse(stream, 400, "{\"ok\":false,\"error\":\"bad request\"}");
            return;
        }

        string method = parts[0].ToUpperInvariant();
        if (method == "OPTIONS")
        {
            WriteResponse(stream, 204, string.Empty);
            return;
        }

        string target = parts[1];
        string path;
        string queryString;
        int question = target.IndexOf('?');
        if (question < 0)
        {
            path = target;
            queryString = string.Empty;
        }
        else
        {
            path = target.Substring(0, question);
            queryString = target.Substring(question + 1);
        }

        string body;
        if (path == "/api/state")
        {
            body = _state() ?? "{\"ok\":true}";
        }
        else if (path == "/api/ping")
        {
            body = "{\"ok\":true,\"name\":\"Silksong Trainer\"}";
        }
        else
        {
            body = Commands.Handle(path, ParseQuery(queryString));
        }

        WriteResponse(stream, 200, body);
    }

    private static Dictionary<string, string> ParseQuery(string queryString)
    {
        var result = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        if (string.IsNullOrEmpty(queryString))
        {
            return result;
        }

        foreach (string pair in queryString.Split('&'))
        {
            if (pair.Length == 0)
            {
                continue;
            }

            int equals = pair.IndexOf('=');
            string key = equals < 0 ? pair : pair.Substring(0, equals);
            string value = equals < 0 ? string.Empty : pair.Substring(equals + 1);
            result[Uri.UnescapeDataString(key.Replace("+", " "))] =
                Uri.UnescapeDataString(value.Replace("+", " "));
        }

        return result;
    }

    private static void WriteResponse(NetworkStream stream, int status, string body)
    {
        byte[] bodyBytes = Encoding.UTF8.GetBytes(body ?? string.Empty);
        string reason = status == 200 ? "OK" : status == 204 ? "No Content" : "Bad Request";
        var header = new StringBuilder(160);
        header.Append("HTTP/1.1 ").Append(status).Append(' ').Append(reason).Append("\r\n");
        header.Append("Content-Type: application/json; charset=utf-8\r\n");
        header.Append("Access-Control-Allow-Origin: *\r\n");
        header.Append("Access-Control-Allow-Methods: GET, POST, OPTIONS\r\n");
        header.Append("Access-Control-Allow-Headers: Content-Type\r\n");
        header.Append("Cache-Control: no-store\r\n");
        header.Append("Content-Length: ").Append(bodyBytes.Length).Append("\r\n");
        header.Append("Connection: close\r\n\r\n");

        byte[] headerBytes = Encoding.ASCII.GetBytes(header.ToString());
        stream.Write(headerBytes, 0, headerBytes.Length);
        if (bodyBytes.Length > 0)
        {
            stream.Write(bodyBytes, 0, bodyBytes.Length);
        }

        stream.Flush();
    }
}
