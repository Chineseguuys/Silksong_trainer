using System;
using System.Collections.Concurrent;
using System.Threading;
using BepInEx;
using BepInEx.Logging;
using BepInEx.Unity.Mono;
using HarmonyLib;
using UnityEngine;

namespace SilksongTrainer;

[BepInPlugin(PluginGuid, "Silksong Trainer", "0.1.0")]
public sealed class TrainerPlugin : BaseUnityPlugin
{
    public const string PluginGuid = "local.silksong.trainer";

    internal static TrainerPlugin Instance;
    internal static ManualLogSource Log;

    private static readonly ConcurrentQueue<Action> MainThreadQueue = new ConcurrentQueue<Action>();

    private Harmony _harmony;
    private HttpApi _api;
    private float _nextSnapshotAt;
    private volatile string _stateJson = "{\"ok\":true,\"inGame\":false,\"playerLoaded\":false}";

    private void Awake()
    {
        Instance = this;
        Log = Logger;

        _harmony = new Harmony(PluginGuid);
        try
        {
            _harmony.PatchAll();
        }
        catch (Exception e)
        {
            Log.LogError("Harmony patch failed: " + e);
        }

        int port = Config.Bind("Server", "Port", 8765, "Local HTTP API port (bound to 127.0.0.1)").Value;
        _api = new HttpApi(port, () => _stateJson);
        try
        {
            _api.Start();
            Log.LogInfo("Silksong Trainer ready: http://127.0.0.1:" + port);
        }
        catch (Exception e)
        {
            Log.LogError("Could not start HTTP API on port " + port + ": " + e.Message);
        }
    }

    private void Update()
    {
        Action action;
        while (MainThreadQueue.TryDequeue(out action))
        {
            try
            {
                action();
            }
            catch (Exception e)
            {
                Log.LogError("Main-thread action failed: " + e);
            }
        }

        try
        {
            Cheats.Tick();
        }
        catch (Exception e)
        {
            Log.LogError("Cheat tick failed: " + e);
        }

        if (Time.unscaledTime >= _nextSnapshotAt)
        {
            _nextSnapshotAt = Time.unscaledTime + 0.1f;
            try
            {
                _stateJson = Snapshot.Build();
            }
            catch (Exception e)
            {
                Log.LogError("Snapshot failed: " + e);
            }
        }
    }

    private void OnDestroy()
    {
        try
        {
            _api?.Stop();
        }
        catch
        {
            // ignored
        }

        _harmony?.UnpatchSelf();
    }

    /// <summary>Run an action on Unity's main thread and wait for it to finish.</summary>
    internal static bool RunOnMainThread(Action action, int timeoutMs = 800)
    {
        var done = new ManualResetEventSlim(false);
        Exception error = null;

        MainThreadQueue.Enqueue(() =>
        {
            try
            {
                action();
            }
            catch (Exception e)
            {
                error = e;
            }
            finally
            {
                done.Set();
            }
        });

        if (!done.Wait(timeoutMs))
        {
            return false;
        }

        if (error != null)
        {
            throw error;
        }

        return true;
    }
}
