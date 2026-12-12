using System;
using System.Globalization;
using System.Text;

namespace SilksongTrainer;

/// <summary>Builds the JSON document consumed by the Flutter front-end.</summary>
public static class Snapshot
{
    public static string Build()
    {
        PlayerData pd = null;
        bool playerLoaded = false;
        try
        {
            playerLoaded = PlayerData.HasInstance;
            if (playerLoaded)
            {
                pd = PlayerData.instance;
            }
        }
        catch
        {
            playerLoaded = false;
        }

        bool inGame = false;
        if (pd != null)
        {
            try
            {
                inGame = HeroController.instance != null;
            }
            catch
            {
                inGame = false;
            }
        }

        string scene = string.Empty;
        try
        {
            var gm = GameManager.SilentInstance;
            if (gm != null)
            {
                scene = gm.GetSceneNameString() ?? string.Empty;
            }
        }
        catch
        {
            // scene is optional
        }

        var sb = new StringBuilder(768);
        sb.Append('{');
        sb.Append("\"ok\":true");
        sb.Append(",\"inGame\":").Append(inGame ? "true" : "false");
        sb.Append(",\"playerLoaded\":").Append(playerLoaded ? "true" : "false");
        sb.Append(",\"scene\":").Append(Quote(scene));

        sb.Append(",\"health\":").Append(pd != null ? pd.health : 0);
        sb.Append(",\"maxHealth\":").Append(pd != null ? pd.maxHealth : 0);
        sb.Append(",\"maxHealthBase\":").Append(pd != null ? pd.maxHealthBase : 0);
        sb.Append(",\"healthBlue\":").Append(pd != null ? pd.healthBlue : 0);
        sb.Append(",\"silk\":").Append(pd != null ? pd.silk : 0);
        sb.Append(",\"silkMax\":").Append(pd != null ? pd.silkMax : 0);
        sb.Append(",\"silkCurrentMax\":").Append(pd != null ? SafeCurrentSilkMax(pd) : 0);
        sb.Append(",\"geo\":").Append(pd != null ? pd.geo : 0);
        sb.Append(",\"shellShards\":").Append(pd != null ? pd.ShellShards : 0);
        sb.Append(",\"nailUpgrades\":").Append(pd != null ? pd.nailUpgrades : 0);
        sb.Append(",\"nailDamage\":").Append(pd != null ? SafeNailDamage(pd) : 0);
        sb.Append(",\"toolKitUpgrades\":").Append(pd != null ? pd.ToolKitUpgrades : 0);
        sb.Append(",\"toolPouchUpgrades\":").Append(pd != null ? pd.ToolPouchUpgrades : 0);
        sb.Append(",\"silkRegenMax\":").Append(pd != null ? pd.silkRegenMax : 0);
        sb.Append(",\"silkSpoolBroken\":").Append(pd != null && pd.IsSilkSpoolBroken ? "true" : "false");
        sb.Append(",\"heartPieces\":").Append(pd != null ? pd.heartPieces : 0);
        sb.Append(",\"silkSpoolParts\":").Append(pd != null ? pd.silkSpoolParts : 0);
        sb.Append(",\"playTime\":").Append(pd != null ? pd.playTime.ToString("0.0", CultureInfo.InvariantCulture) : "0");

        sb.Append(",\"skills\":{");
        sb.Append("\"hasDash\":").Append(Bool(pd, p => p.hasDash));
        sb.Append(",\"hasBrolly\":").Append(Bool(pd, p => p.hasBrolly));
        sb.Append(",\"hasWalljump\":").Append(Bool(pd, p => p.hasWalljump));
        sb.Append(",\"hasDoubleJump\":").Append(Bool(pd, p => p.hasDoubleJump));
        sb.Append(",\"hasHarpoonDash\":").Append(Bool(pd, p => p.hasHarpoonDash));
        sb.Append(",\"hasSuperJump\":").Append(Bool(pd, p => p.hasSuperJump));
        sb.Append(",\"hasChargeSlash\":").Append(Bool(pd, p => p.hasChargeSlash));
        sb.Append(",\"hasNeedolin\":").Append(Bool(pd, p => p.hasNeedolin));
        sb.Append(",\"hasNeedleThrow\":").Append(Bool(pd, p => p.hasNeedleThrow));
        sb.Append(",\"hasThreadSphere\":").Append(Bool(pd, p => p.hasThreadSphere));
        sb.Append(",\"hasParry\":").Append(Bool(pd, p => p.hasParry));
        sb.Append(",\"hasSilkCharge\":").Append(Bool(pd, p => p.hasSilkCharge));
        sb.Append(",\"hasSilkBomb\":").Append(Bool(pd, p => p.hasSilkBomb));
        sb.Append(",\"hasSilkBossNeedle\":").Append(Bool(pd, p => p.hasSilkBossNeedle));
        sb.Append('}');

        sb.Append(",\"cheats\":{");
        sb.Append("\"godMode\":").Append(Cheats.GodMode ? "true" : "false");
        sb.Append(",\"preventDeath\":").Append(Cheats.PreventDeath ? "true" : "false");
        sb.Append(",\"infiniteHealth\":").Append(Cheats.InfiniteHealth ? "true" : "false");
        sb.Append(",\"infiniteSilk\":").Append(Cheats.InfiniteSilk ? "true" : "false");
        sb.Append(",\"oneHitKill\":").Append(Cheats.OneHitKill ? "true" : "false");
        sb.Append(",\"infiniteAirJump\":").Append(Cheats.InfiniteAirJump ? "true" : "false");
        sb.Append(",\"silkDrainDisabled\":").Append(Cheats.SilkDrainDisabled ? "true" : "false");
        sb.Append(",\"quickHeal\":").Append(Cheats.QuickHeal ? "true" : "false");
        sb.Append(",\"gameSpeed\":").Append(Cheats.GameSpeed.ToString("0.00", CultureInfo.InvariantCulture));
        sb.Append(",\"needleDamageBonus\":").Append(Cheats.NeedleDamageBonus);
        sb.Append(",\"silkGainPercent\":").Append(Cheats.SilkGainPercent);
        sb.Append('}');

        sb.Append('}');
        return sb.ToString();
    }

    private static string Bool(PlayerData pd, Func<PlayerData, bool> getter)
    {
        if (pd == null)
        {
            return "false";
        }

        try
        {
            return getter(pd) ? "true" : "false";
        }
        catch
        {
            return "false";
        }
    }

    private static int SafeCurrentSilkMax(PlayerData pd)
    {
        try
        {
            return pd.CurrentSilkMax;
        }
        catch
        {
            return pd.silkMax;
        }
    }

    private static int SafeNailDamage(PlayerData pd)
    {
        try
        {
            return pd.nailDamage;
        }
        catch
        {
            return 0;
        }
    }

    internal static string Quote(string value)
    {
        if (string.IsNullOrEmpty(value))
        {
            return "\"\"";
        }

        var sb = new StringBuilder(value.Length + 2);
        sb.Append('"');
        foreach (char c in value)
        {
            switch (c)
            {
                case '"': sb.Append("\\\""); break;
                case '\\': sb.Append("\\\\"); break;
                case '\n': sb.Append("\\n"); break;
                case '\r': sb.Append("\\r"); break;
                case '\t': sb.Append("\\t"); break;
                default:
                    if (c < 32)
                    {
                        sb.Append("\\u").Append(((int)c).ToString("x4"));
                    }
                    else
                    {
                        sb.Append(c);
                    }
                    break;
            }
        }
        sb.Append('"');
        return sb.ToString();
    }
}
