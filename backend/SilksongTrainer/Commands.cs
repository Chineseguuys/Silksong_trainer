using System;
using System.Collections.Generic;
using System.Globalization;
using GlobalEnums;

namespace SilksongTrainer;

/// <summary>HTTP command handlers. All game-object access happens on Unity's main thread.</summary>
public static class Commands
{
    public static string Handle(string path, Dictionary<string, string> query)
    {
        switch (path)
        {
            case "/api/ping":
                return Ok();
            case "/api/set":
                return Set(query);
            case "/api/cheat":
                return Cheat(query);
            case "/api/action":
                return RunAction(query);
            case "/api/tools":
                return RunMain(Tools.BuildJson);
            case "/api/tool":
                return SetTool(query);
            case "/api/tools/clear":
                return RunMain(Tools.ClearForced);
            case "/api/fleas":
                return RunMain(Collectibles.BuildFleasJson);
            case "/api/fleas/pins":
                return SetFleaPins(query);
            case "/api/collectibles":
                return RunMain(Collectibles.BuildCollectiblesJson);
            case "/api/collectibles/scene":
                return RunMain(Collectibles.BuildSceneCollectiblesJson);
            case "/api/pd":
                return GetPdFields(query);
            case "/api/persistent":
                return GetPersistentBools(query);
            case "/api/relics":
                return RunMain(GameStatus.BuildRelicsJson);
            case "/api/player":
                return RunMain(PlayerPosition.BuildJson);
            case "/api/crests":
                return RunMain(GameStatus.BuildCrestsJson);
            default:
                return Err("unknown endpoint");
        }
    }

    private static string RunMain(Func<string> action)
    {
        string result = null;
        bool ran;
        try
        {
            ran = TrainerPlugin.RunOnMainThread(() => result = action());
        }
        catch (Exception e)
        {
            return Err(e.Message);
        }

        if (!ran)
        {
            return Err("game did not respond (is it paused?)");
        }

        return result ?? Err("no result");
    }

    private static string GetPdFields(Dictionary<string, string> query)
    {
        query.TryGetValue("fields", out string fields);
        return RunMain(() => GameStatus.BuildPdJson(fields ?? string.Empty));
    }

    private static string GetPersistentBools(Dictionary<string, string> query)
    {
        query.TryGetValue("keys", out string keys);
        return RunMain(() => GameStatus.BuildPersistentBoolsJson(keys ?? string.Empty));
    }

    private static string SetFleaPins(Dictionary<string, string> query)
    {
        bool enabled = !query.TryGetValue("enabled", out string raw) || IsTrue(raw);
        return RunMain(() => Collectibles.SetFleaPins(enabled));
    }

    private static string SetTool(Dictionary<string, string> query)
    {
        if (!query.TryGetValue("name", out string name) || string.IsNullOrEmpty(name))
        {
            return Err("missing name");
        }

        bool enabled = !query.TryGetValue("enabled", out string raw) || IsTrue(raw);
        return RunMain(() => Tools.SetForced(name, enabled));
    }

    private static string Set(Dictionary<string, string> query)
    {
        if (!query.TryGetValue("field", out string field) || string.IsNullOrEmpty(field))
        {
            return Err("missing field");
        }

        if (!query.TryGetValue("value", out string raw) || string.IsNullOrEmpty(raw))
        {
            return Err("missing value");
        }

        string error = null;
        bool ran;
        try
        {
            ran = TrainerPlugin.RunOnMainThread(() => error = ApplySet(field, raw));
        }
        catch (Exception e)
        {
            return Err(e.Message);
        }

        if (!ran)
        {
            return Err("game did not respond (is it paused?)");
        }

        return error == null ? Ok() : Err(error);
    }

    private static string ApplySet(string field, string raw)
    {
        if (field == "silkGainPercent")
        {
            if (!TryInt(raw, out int percent)) return "invalid number";
            Cheats.SilkGainPercent = Clamp(percent, 100, 500);
            Cheats.SilkGainCarry = 0;
            return null;
        }

        PlayerData pd;
        try
        {
            if (!PlayerData.HasInstance || (pd = PlayerData.instance) == null)
            {
                return "not in a game (no player data)";
            }

            if (!InGameplay())
            {
                return "not in gameplay (enter a save first)";
            }
        }
        catch (Exception e)
        {
            return "player data unavailable: " + e.Message;
        }

        switch (field)
        {
            case "health":
            {
                if (!TryInt(raw, out int value)) return "invalid number";
                pd.health = Clamp(value, 0, Math.Max(1, pd.CurrentMaxHealth));
                EventRegister.SendEvent(EventRegisterEvents.HealthUpdate);
                return null;
            }

            case "maxHealth":
            {
                if (!TryInt(raw, out int value)) return "invalid number";
                value = Clamp(value, 1, 20);
                pd.maxHealthBase = value;
                pd.maxHealth = value;
                pd.health = value;
                EventRegister.SendEvent(EventRegisterEvents.HealthUpdate);
                HudRefresh.Masks();
                return null;
            }

            case "silk":
            {
                if (!TryInt(raw, out int value)) return "invalid number";
                pd.silk = Clamp(value, 0, Math.Max(0, pd.CurrentSilkMax));
                HudRefresh.Silk();
                return null;
            }

            case "silkMax":
            {
                if (!TryInt(raw, out int value)) return "invalid number";
                value = Clamp(value, 1, 18);
                pd.silkMax = value;
                // A broken spool pins the effective maximum to 9. Raising the
                // cap above 9 only makes sense once the spool is repaired.
                if (value > 9 && pd.IsSilkSpoolBroken)
                {
                    pd.IsSilkSpoolBroken = false;
                    EventRegister.SendEvent("SPOOL UNBROKEN");
                }
                pd.silk = Clamp(pd.silk, 0, Math.Max(0, pd.CurrentSilkMaxBasic));
                HudRefresh.Silk();
                return null;
            }

            case "silkSpoolBroken":
            {
                if (!TryBool(raw, out bool value)) return "invalid boolean";
                pd.IsSilkSpoolBroken = value;
                if (!value)
                {
                    EventRegister.SendEvent("SPOOL UNBROKEN");
                }
                pd.silk = Clamp(pd.silk, 0, Math.Max(0, pd.CurrentSilkMaxBasic));
                HudRefresh.Silk();
                return null;
            }

            case "silkRegenMax":
            {
                if (!TryInt(raw, out int value)) return "invalid number";
                pd.silkRegenMax = Clamp(value, 0, 10);
                return null;
            }

            case "geo":
            {
                if (!TryInt(raw, out int value)) return "invalid number";
                pd.geo = Clamp(value, 0, 9999999);
                CurrencyCounter.RefreshStartCount(CurrencyType.Money);
                return null;
            }

            case "shellShards":
            {
                if (!TryInt(raw, out int value)) return "invalid number";
                pd.ShellShards = Clamp(value, 0, 9999999);
                CurrencyCounter.RefreshStartCount(CurrencyType.Shard);
                return null;
            }

            case "nailUpgrades":
            {
                if (!TryInt(raw, out int value)) return "invalid number";
                pd.nailUpgrades = Clamp(value, 0, 4);
                PlayMakerFSM.BroadcastEvent("UPDATE NAIL DAMAGE");
                return null;
            }

            case "toolKitUpgrades":
            {
                if (!TryInt(raw, out int value)) return "invalid number";
                pd.ToolKitUpgrades = Clamp(value, 0, 4);
                return null;
            }

            case "toolPouchUpgrades":
            {
                if (!TryInt(raw, out int value)) return "invalid number";
                pd.ToolPouchUpgrades = Clamp(value, 0, 4);
                return null;
            }

            case "needleDamageBonus":
            {
                if (!TryInt(raw, out int value)) return "invalid number";
                Cheats.NeedleDamageBonus = Clamp(value, 0, 9999);
                PlayMakerFSM.BroadcastEvent("UPDATE NAIL DAMAGE");
                return null;
            }

            case "gameSpeed":
            {
                if (!TryFloat(raw, out float value)) return "invalid number";
                Cheats.GameSpeed = Clamp(value, 0.25f, 3.0f);
                return null;
            }

            case "hasDash":
            case "hasBrolly":
            case "hasWalljump":
            case "hasDoubleJump":
            case "hasHarpoonDash":
            case "hasSuperJump":
            case "hasChargeSlash":
            case "hasNeedolin":
            case "hasNeedleThrow":
            case "hasThreadSphere":
            case "hasParry":
            case "hasSilkCharge":
            case "hasSilkBomb":
            case "hasSilkBossNeedle":
            {
                if (!TryBool(raw, out bool value)) return "invalid boolean";
                SetSkill(pd, field, value);
                return null;
            }

            default:
                return "unknown field: " + field;
        }
    }

    private static string Cheat(Dictionary<string, string> query)
    {
        if (!query.TryGetValue("name", out string name) || string.IsNullOrEmpty(name))
        {
            return Err("missing name");
        }

        bool enabled = !query.TryGetValue("enabled", out string raw) || IsTrue(raw);

        switch (name)
        {
            case "godMode": Cheats.GodMode = enabled; break;
            case "preventDeath": Cheats.PreventDeath = enabled; break;
            case "infiniteHealth": Cheats.InfiniteHealth = enabled; break;
            case "infiniteSilk": Cheats.InfiniteSilk = enabled; break;
            case "oneHitKill": Cheats.OneHitKill = enabled; break;
            case "infiniteAirJump": Cheats.InfiniteAirJump = enabled; break;
            case "silkDrainDisabled": Cheats.SilkDrainDisabled = enabled; break;
            case "quickHeal": Cheats.QuickHeal = enabled; break;
            case "resetAll":
                ResetAll();
                break;
            default:
                return Err("unknown cheat: " + name);
        }

        return Ok();
    }

    private static string RunAction(Dictionary<string, string> query)
    {
        if (!query.TryGetValue("name", out string name) || string.IsNullOrEmpty(name))
        {
            return Err("missing name");
        }

        string error = null;
        bool ran;
        try
        {
            ran = TrainerPlugin.RunOnMainThread(() => error = ApplyAction(name));
        }
        catch (Exception e)
        {
            return Err(e.Message);
        }

        if (!ran)
        {
            return Err("game did not respond (is it paused?)");
        }

        return error == null ? Ok() : Err(error);
    }

    private static string ApplyAction(string name)
    {
        if (!PlayerData.HasInstance || PlayerData.instance == null)
        {
            return "not in a game (no player data)";
        }

        if (!InGameplay())
        {
            return "not in gameplay (enter a save first)";
        }

        PlayerData pd = PlayerData.instance;
        switch (name)
        {
            case "heal":
                pd.health = Math.Max(1, pd.CurrentMaxHealth);
                EventRegister.SendEvent(EventRegisterEvents.HealthUpdate);
                return null;

            case "refillSilk":
                pd.silk = Math.Max(0, pd.CurrentSilkMax);
                HudRefresh.Silk();
                return null;

            case "refillAll":
                pd.health = Math.Max(1, pd.CurrentMaxHealth);
                pd.silk = Math.Max(0, pd.CurrentSilkMax);
                EventRegister.SendEvent(EventRegisterEvents.HealthUpdate);
                HudRefresh.Silk();
                return null;

            case "giveAllSkills":
                GiveAllSkills(pd);
                return null;

            case "resetAll":
                ResetAll();
                return null;

            default:
                return "unknown action: " + name;
        }
    }

    private static bool InGameplay()
    {
        try
        {
            return HeroController.instance != null;
        }
        catch
        {
            return false;
        }
    }

    private static void SetSkill(PlayerData pd, string field, bool value)
    {
        switch (field)
        {
            case "hasDash": pd.hasDash = value; break;
            case "hasBrolly": pd.hasBrolly = value; break;
            case "hasWalljump": pd.hasWalljump = value; break;
            case "hasDoubleJump": pd.hasDoubleJump = value; break;
            case "hasHarpoonDash": pd.hasHarpoonDash = value; break;
            case "hasSuperJump": pd.hasSuperJump = value; break;
            case "hasChargeSlash": pd.hasChargeSlash = value; break;
            case "hasNeedolin":
                pd.hasNeedolin = value;
                if (!value)
                {
                    pd.UnlockedFastTravelTeleport = false;
                    pd.hasNeedolinMemoryPowerup = false;
                }
                break;
            case "hasNeedleThrow": pd.hasNeedleThrow = value; break;
            case "hasThreadSphere": pd.hasThreadSphere = value; break;
            case "hasParry": pd.hasParry = value; break;
            case "hasSilkCharge": pd.hasSilkCharge = value; break;
            case "hasSilkBomb": pd.hasSilkBomb = value; break;
            case "hasSilkBossNeedle": pd.hasSilkBossNeedle = value; break;
        }
    }

    private static bool TryBool(string raw, out bool value)
    {
        value = false;
        if (string.IsNullOrEmpty(raw))
        {
            return false;
        }

        raw = raw.Trim().ToLowerInvariant();
        if (raw == "1" || raw == "true" || raw == "on" || raw == "yes")
        {
            value = true;
            return true;
        }

        if (raw == "0" || raw == "false" || raw == "off" || raw == "no")
        {
            value = false;
            return true;
        }

        return false;
    }

    private static void GiveAllSkills(PlayerData pd)
    {
        pd.hasDash = true;
        pd.hasBrolly = true;
        pd.hasWalljump = true;
        pd.hasHarpoonDash = true;
        pd.hasDoubleJump = true;
        pd.hasSuperJump = true;

        pd.hasNeedolin = true;
        pd.UnlockedFastTravelTeleport = true;
        pd.hasNeedolinMemoryPowerup = true;

        pd.hasChargeSlash = true;
        pd.hasNeedleThrow = true;
        pd.hasThreadSphere = true;
        pd.hasParry = true;
        pd.hasSilkCharge = true;
        pd.hasSilkBomb = true;
        pd.hasSilkBossNeedle = true;

        pd.nailUpgrades = 4;
        pd.ToolKitUpgrades = 4;
        pd.ToolPouchUpgrades = 4;
        pd.silkRegenMax = 3;

        PlayMakerFSM.BroadcastEvent("UPDATE NAIL DAMAGE");
    }

    private static void ResetAll()
    {
        Cheats.GodMode = false;
        Cheats.PreventDeath = false;
        Cheats.InfiniteHealth = false;
        Cheats.InfiniteSilk = false;
        Cheats.OneHitKill = false;
        Cheats.InfiniteAirJump = false;
        Cheats.SilkDrainDisabled = false;
        Cheats.QuickHeal = false;
        Cheats.NeedleDamageBonus = 0;
        Cheats.GameSpeed = 1.0f;
        Cheats.SilkGainPercent = 100;
        Cheats.SilkGainCarry = 0;
    }

    private static bool IsTrue(string raw)
    {
        if (string.IsNullOrEmpty(raw))
        {
            return false;
        }

        raw = raw.Trim().ToLowerInvariant();
        return raw == "1" || raw == "true" || raw == "on" || raw == "yes";
    }

    private static bool TryInt(string raw, out int value)
    {
        return int.TryParse(raw, NumberStyles.Integer, CultureInfo.InvariantCulture, out value);
    }

    private static bool TryFloat(string raw, out float value)
    {
        return float.TryParse(raw, NumberStyles.Float, CultureInfo.InvariantCulture, out value);
    }

    private static int Clamp(int value, int min, int max)
    {
        if (value < min) return min;
        if (value > max) return max;
        return value;
    }

    private static float Clamp(float value, float min, float max)
    {
        if (value < min) return min;
        if (value > max) return max;
        return value;
    }

    private static string Ok()
    {
        return "{\"ok\":true}";
    }

    private static string Err(string message)
    {
        return "{\"ok\":false,\"error\":\"" + Escape(message) + "\"}";
    }

    private static string Escape(string value)
    {
        return (value ?? string.Empty)
            .Replace("\\", "\\\\")
            .Replace("\"", "\\\"")
            .Replace("\n", " ")
            .Replace("\r", " ");
    }
}
