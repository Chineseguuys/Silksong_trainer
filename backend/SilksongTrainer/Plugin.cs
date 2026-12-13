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

    private static readonly ConcurrentQueue<QueuedAction> MainThreadQueue =
        new ConcurrentQueue<QueuedAction>();

    private static long _lastUpdateTicks;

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
        // The game pauses Unity's normal player loop in menus and during some
        // scene loads. HTTP commands use this timestamp to reject work instead
        // of queueing actions that would all run in one burst later.
        Interlocked.Exchange(ref _lastUpdateTicks, DateTime.UtcNow.Ticks);

        while (MainThreadQueue.TryDequeue(out QueuedAction pending))
        {
            if (!pending.TryStart())
            {
                continue; // timed out and cancelled before it started
            }

            try
            {
                pending.Action();
            }
            catch (Exception e)
            {
                pending.Error = e;
                Log.LogError("Main-thread action failed: " + e);
            }
            finally
            {
                pending.Complete();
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

    /// <summary>
    /// Run an action on Unity's main thread and wait for it to finish.
    /// Returns false immediately while the game is in a menu/loading state
    /// where Unity's Update loop is paused.
    /// </summary>
    internal static bool RunOnMainThread(Action action, int timeoutMs = 800)
    {
        if (!IsUpdateAlive())
        {
            return false;
        }

        var pending = new QueuedAction(action);
        MainThreadQueue.Enqueue(pending);

        if (!pending.Done.Wait(timeoutMs))
        {
            // Do not leave stale work queued: it would all execute in one
            // burst when the game resumes and cause a visible hitch.
            pending.Cancel();
            return false;
        }

        if (pending.Error != null)
        {
            throw pending.Error;
        }

        return true;
    }

    internal static bool IsUpdateAlive()
    {
        long last = Interlocked.Read(ref _lastUpdateTicks);
        if (last == 0)
        {
            return false;
        }

        return DateTime.UtcNow.Ticks - last < TimeSpan.TicksPerSecond;
    }

    private sealed class QueuedAction
    {
        private int _state; // 0 = queued, 1 = running, 2 = cancelled

        internal readonly Action Action;
        internal readonly ManualResetEventSlim Done = new ManualResetEventSlim(false);
        internal Exception Error;

        internal QueuedAction(Action action)
        {
            Action = action;
        }

        internal bool TryStart()
        {
            return Interlocked.CompareExchange(ref _state, 1, 0) == 0;
        }

        internal void Cancel()
        {
            Interlocked.CompareExchange(ref _state, 2, 0);
        }

        internal void Complete()
        {
            Done.Set();
        }
    }
}
