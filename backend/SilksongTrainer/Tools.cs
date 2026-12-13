using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;

namespace SilksongTrainer;

/// <summary>
/// Force-activates tools through the game's own ExtraToolEquips mechanism, so a
/// tool works without occupying a crest slot.
/// </summary>
public static class Tools
{
    internal const string SlotPrefix = "Trainer_";

    internal static string SlotId(string toolName)
    {
        return SlotPrefix + toolName;
    }

    public static string BuildJson()
    {
        var sb = new StringBuilder(4096);
        sb.Append("{\"ok\":true");

        if (!PlayerData.HasInstance)
        {
            sb.Append(",\"inGame\":false,\"tools\":[]}");
            return sb.ToString();
        }

        var pd = PlayerData.instance;
        if (pd == null)
        {
            sb.Append(",\"inGame\":false,\"tools\":[]}");
            return sb.ToString();
        }

        List<ToolCrestsData.SlotData> crestSlots = null;
        try
        {
            var crestData = pd.ToolEquips.GetData(pd.CurrentCrestID);
            crestSlots = crestData.Slots;
        }
        catch
        {
            // no crest data yet
        }

        var entries = new List<ToolEntry>();
        try
        {
            foreach (ToolItem tool in ToolItemManager.GetAllTools())
            {
                if (tool == null)
                {
                    continue;
                }

                string name = tool.name;
                if (string.IsNullOrEmpty(name))
                {
                    continue;
                }

                var extra = pd.ExtraToolEquips.GetData(SlotId(name));
                bool forced = extra.EquippedTool == name;
                bool equipped = crestSlots != null &&
                                crestSlots.Any(slot => slot.EquippedTool == name);
                bool active = false;
                bool unlocked = false;
                try
                {
                    active = ToolItemManager.IsToolEquipped(name);
                }
                catch
                {
                    // ignored
                }

                try
                {
                    unlocked = tool.IsUnlockedNotHidden;
                }
                catch
                {
                    // ignored
                }

                string display = name;
                try
                {
                    string localized = tool.DisplayName.ToString();
                    if (!string.IsNullOrEmpty(localized) &&
                        !localized.StartsWith("!!", StringComparison.Ordinal))
                    {
                        display = localized;
                    }
                }
                catch
                {
                    // fall back to the internal name
                }

                string description = string.Empty;
                try
                {
                    string localized = tool.Description.ToString();
                    if (!string.IsNullOrEmpty(localized) && !localized.StartsWith("!!", StringComparison.Ordinal))
                    {
                        description = CleanRichText(localized);
                    }
                }
                catch
                {
                    // descriptions are optional
                }

                entries.Add(new ToolEntry
                {
                    Name = name,
                    Display = display,
                    Description = description,
                    Type = tool.Type,
                    Unlocked = unlocked,
                    Equipped = equipped,
                    Forced = forced,
                    Active = active,
                });
            }
        }
        catch (Exception e)
        {
            TrainerPlugin.Log?.LogWarning("Tool enumeration failed: " + e.Message);
        }

        entries.Sort((a, b) =>
        {
            int type = a.Type.CompareTo(b.Type);
            if (type != 0)
            {
                return type;
            }

            return string.Compare(a.Display, b.Display, StringComparison.OrdinalIgnoreCase);
        });

        sb.Append(",\"inGame\":true,\"tools\":[");
        for (int i = 0; i < entries.Count; i++)
        {
            ToolEntry entry = entries[i];
            if (i > 0)
            {
                sb.Append(',');
            }

            sb.Append('{');
            sb.Append("\"name\":").Append(Snapshot.Quote(entry.Name));
            sb.Append(",\"display\":").Append(Snapshot.Quote(entry.Display));
            sb.Append(",\"description\":").Append(Snapshot.Quote(entry.Description));
            sb.Append(",\"type\":").Append(Snapshot.Quote(entry.Type.ToString()));
            sb.Append(",\"typeOrder\":").Append((int)entry.Type);
            sb.Append(",\"unlocked\":").Append(entry.Unlocked ? "true" : "false");
            sb.Append(",\"equipped\":").Append(entry.Equipped ? "true" : "false");
            sb.Append(",\"forced\":").Append(entry.Forced ? "true" : "false");
            sb.Append(",\"active\":").Append(entry.Active ? "true" : "false");
            sb.Append('}');
        }

        sb.Append("]}");
        return sb.ToString();
    }

    /// <summary>Unity/TMP rich-text tags are not rendered by Flutter's Text widget.</summary>
    internal static string CleanRichText(string value)
    {
        return System.Text.RegularExpressions.Regex
            .Replace(value, "</?[a-zA-Z][^>]*>", string.Empty)
            .Trim();
    }

    public static string SetForced(string toolName, bool enabled)
    {
        if (!PlayerData.HasInstance || PlayerData.instance == null)
        {
            return "{\"ok\":false,\"error\":\"not in a game\"}";
        }

        ToolItem tool = ToolItemManager.GetToolByName(toolName);
        if (tool == null)
        {
            return "{\"ok\":false,\"error\":\"unknown tool\"}";
        }

        ToolItemManager.SetExtraEquippedTool(
            SlotId(tool.name),
            enabled ? tool.name : string.Empty);

        return "{\"ok\":true}";
    }

    public static string ClearForced()
    {
        if (!PlayerData.HasInstance || PlayerData.instance == null)
        {
            return "{\"ok\":false,\"error\":\"not in a game\"}";
        }

        var slots = new List<string>();
        foreach (var pair in PlayerData.instance.ExtraToolEquips.Enumerate())
        {
            if (pair.Key != null && pair.Key.StartsWith(SlotPrefix, StringComparison.Ordinal))
            {
                slots.Add(pair.Key);
            }
        }

        foreach (string slot in slots)
        {
            ToolItemManager.SetExtraEquippedTool(slot, string.Empty);
        }

        return "{\"ok\":true}";
    }

    private sealed class ToolEntry
    {
        public string Name;
        public string Display;
        public string Description;
        public ToolItemType Type;
        public bool Unlocked;
        public bool Equipped;
        public bool Forced;
        public bool Active;
    }
}
