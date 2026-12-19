using System;
using System.Collections.Generic;
using System.Linq;
using System.Reflection;
using System.Text;
using UnityEngine;

namespace SilksongTrainer;

/// <summary>
/// Flea tracker map pins and collectable item status. Fleas already have
/// official MapPin objects in GameMap; the other collectables do not have a
/// global location database, only their collectable state.
/// </summary>
public static class Collectibles
{
    private static readonly Dictionary<string, ItemMeta> MetaCache =
        new Dictionary<string, ItemMeta>(StringComparer.Ordinal);

    private static List<CollectableItem> _itemListCache;

    private static readonly string[] FleaPinFields =
    {
        "hasPinFleaMarrowlands",
        "hasPinFleaMidlands",
        "hasPinFleaBlastedlands",
        "hasPinFleaCitadel",
        "hasPinFleaPeaklands",
        "hasPinFleaMucklands",
    };

    public static string BuildFleasJson()
    {
        var sb = new StringBuilder(2048);
        sb.Append("{\"ok\":true");

        if (!PlayerData.HasInstance || PlayerData.instance == null)
        {
            sb.Append(",\"inGame\":false,\"total\":0,\"collected\":0,\"groups\":[],\"fleas\":[]}");
            return sb.ToString();
        }

        PlayerData pd = PlayerData.instance;
        var fleas = new List<FleaEntry>();

        try
        {
            foreach (FieldInfo field in typeof(PlayerData).GetFields(
                         BindingFlags.Instance | BindingFlags.Public))
            {
                if (!field.Name.StartsWith("SavedFlea_", StringComparison.Ordinal) ||
                    field.FieldType != typeof(bool))
                {
                    continue;
                }

                bool collected = (bool)field.GetValue(pd);
                fleas.Add(new FleaEntry
                {
                    Field = field.Name,
                    Scene = field.Name.Substring("SavedFlea_".Length),
                    Collected = collected,
                });
            }
        }
        catch (Exception e)
        {
            TrainerPlugin.Log?.LogWarning("Flea enumeration failed: " + e.Message);
        }

        fleas.Sort((a, b) => string.Compare(a.Scene, b.Scene, StringComparison.OrdinalIgnoreCase));
        int collectedCount = fleas.Count(f => f.Collected);

        sb.Append(",\"inGame\":true");
        sb.Append(",\"total\":").Append(fleas.Count);
        sb.Append(",\"collected\":").Append(collectedCount);

        sb.Append(",\"groups\":[");
        for (int i = 0; i < FleaPinFields.Length; i++)
        {
            if (i > 0) sb.Append(',');
            bool enabled = false;
            try
            {
                FieldInfo field = typeof(PlayerData).GetField(
                    FleaPinFields[i], BindingFlags.Instance | BindingFlags.Public);
                if (field != null)
                {
                    enabled = (bool)field.GetValue(pd);
                }
            }
            catch
            {
                // ignored
            }

            sb.Append('{');
            sb.Append("\"field\":").Append(Snapshot.Quote(FleaPinFields[i]));
            sb.Append(",\"enabled\":").Append(enabled ? "true" : "false");
            sb.Append('}');
        }
        sb.Append(']');

        sb.Append(",\"fleas\":[");
        for (int i = 0; i < fleas.Count; i++)
        {
            if (i > 0) sb.Append(',');
            FleaEntry flea = fleas[i];
            sb.Append('{');
            sb.Append("\"field\":").Append(Snapshot.Quote(flea.Field));
            sb.Append(",\"scene\":").Append(Snapshot.Quote(flea.Scene));
            sb.Append(",\"collected\":").Append(flea.Collected ? "true" : "false");
            sb.Append('}');
        }
        sb.Append("]}");
        return sb.ToString();
    }

    public static string SetFleaPins(bool enabled)
    {
        if (!PlayerData.HasInstance || PlayerData.instance == null)
        {
            return "{\"ok\":false,\"error\":\"not in a game\"}";
        }

        PlayerData pd = PlayerData.instance;
        foreach (string name in FleaPinFields)
        {
            FieldInfo field = typeof(PlayerData).GetField(
                name, BindingFlags.Instance | BindingFlags.Public);
            field?.SetValue(pd, enabled);
        }

        try
        {
            GameManager.SilentInstance?.UpdateGameMap();
        }
        catch
        {
            // the map may not be loaded yet
        }

        return "{\"ok\":true}";
    }

    public static string BuildCollectiblesJson()
    {
        var sb = new StringBuilder(8192);
        sb.Append("{\"ok\":true");

        CollectableItemManager manager = CollectableItemManager.Instance;
        if (manager == null || HeroController.instance == null)
        {
            sb.Append(",\"inGame\":false,\"items\":[]}");
            return sb.ToString();
        }

        var entries = new List<ItemEntry>();
        try
        {
            foreach (CollectableItem item in GetItems(manager))
            {
                string name = item.name;
                if (string.IsNullOrEmpty(name))
                {
                    continue;
                }

                ItemMeta meta = GetMeta(item);
                int amount = Safe(() => item.CollectedAmount, 0);
                bool atMax = Safe(() => item.IsAtMax(), false);
                // Deposited mementos / reelbugs are removed from inventory; deposited
                // relics no longer count as "in inventory" for CollectableItemRelicType.
                bool deposited = false;
                try
                {
                    PlayerData pdata = PlayerData.instance;
                    if (pdata != null)
                    {
                        if (pdata.MementosDeposited != null &&
                            pdata.MementosDeposited.GetData(name).IsDeposited)
                        {
                            deposited = true;
                        }

                        if (!deposited && pdata.ReelbugsDeposited != null &&
                            pdata.ReelbugsDeposited.GetData(name).IsDeposited)
                        {
                            deposited = true;
                        }

                        if (!deposited && item is CollectableItemRelicType relicType &&
                            relicType.Relics != null)
                        {
                            foreach (CollectableRelic relic in relicType.Relics)
                            {
                                if (relic == null)
                                {
                                    continue;
                                }

                                CollectableRelicsData.Data relicData = relic.SavedData;
                                if (relicData.IsCollected || relicData.IsDeposited)
                                {
                                    deposited = true;
                                    break;
                                }
                            }
                        }
                    }
                }
                catch
                {
                    // keep deposited false
                }

                bool collected = amount > 0 || atMax || deposited;

                // The master list contains unused/placeholder collectables with
                // missing localisation keys ("!!/!!"). Hide those unless the
                // player already owns one.
                if (!meta.ValidDisplay && !collected)
                {
                    continue;
                }

                entries.Add(new ItemEntry
                {
                    Name = name,
                    Display = meta.Display,
                    Description = meta.Description,
                    Amount = amount,
                    Unique = meta.Unique,
                    AtMax = atMax,
                    Collected = collected,
                    Deposited = deposited,
                });
            }
        }
        catch (Exception e)
        {
            TrainerPlugin.Log?.LogWarning("Collectable enumeration failed: " + e.Message);
        }

        entries.Sort((a, b) =>
            string.Compare(a.Display, b.Display, StringComparison.OrdinalIgnoreCase));

        sb.Append(",\"inGame\":true,\"items\":[");
        for (int i = 0; i < entries.Count; i++)
        {
            if (i > 0) sb.Append(',');
            ItemEntry entry = entries[i];
            sb.Append('{');
            sb.Append("\"name\":").Append(Snapshot.Quote(entry.Name));
            sb.Append(",\"display\":").Append(Snapshot.Quote(entry.Display));
            sb.Append(",\"description\":").Append(Snapshot.Quote(entry.Description));
            sb.Append(",\"amount\":").Append(entry.Amount);
            sb.Append(",\"unique\":").Append(entry.Unique ? "true" : "false");
            sb.Append(",\"atMax\":").Append(entry.AtMax ? "true" : "false");
            sb.Append(",\"collected\":").Append(entry.Collected ? "true" : "false");
            sb.Append(",\"deposited\":").Append(entry.Deposited ? "true" : "false");
            sb.Append('}');
        }
        sb.Append("]}");
        return sb.ToString();
    }

    public static string BuildSceneCollectiblesJson()
    {
        var sb = new StringBuilder(2048);
        sb.Append("{\"ok\":true");
        if (!PlayerData.HasInstance || PlayerData.instance == null)
        {
            sb.Append(",\"scene\":\"\",\"items\":[]}");
            return sb.ToString();
        }

        string scene = string.Empty;
        try
        {
            GameManager gm = GameManager.SilentInstance;
            if (gm == null || gm.IsInSceneTransition || HeroController.instance == null)
            {
                // Do not scan a half-loaded scene: FindObjectsByType would hit
                // the main thread while the game is still constructing it.
                sb.Append(",\"scene\":\"\",\"items\":[]}");
                return sb.ToString();
            }

            scene = gm.GetSceneNameString() ?? string.Empty;
        }
        catch
        {
            sb.Append(",\"scene\":\"\",\"items\":[]}");
            return sb.ToString();
        }

        var entries = new List<SceneItemEntry>();
        try
        {
            foreach (CollectableItemPickup pickup in UnityEngine.Object.FindObjectsByType<CollectableItemPickup>(
                         FindObjectsSortMode.None))
            {
                if (pickup == null)
                {
                    continue;
                }

                SavedItem savedItem;
                try
                {
                    savedItem = pickup.Item;
                }
                catch
                {
                    continue;
                }

                if (!(savedItem is CollectableItem item))
                {
                    continue;
                }

                ItemMeta meta = GetMeta(item);
                if (!meta.Unique)
                {
                    continue;
                }

                int amount = Safe(() => item.CollectedAmount, 0);
                Vector3 position = pickup.transform.position;
                entries.Add(new SceneItemEntry
                {
                    Name = item.name,
                    Display = meta.Display,
                    X = position.x,
                    Y = position.y,
                    Collected = amount > 0,
                });
            }
        }
        catch (Exception e)
        {
            TrainerPlugin.Log?.LogWarning("Scene collectable enumeration failed: " + e.Message);
        }

        entries.Sort((a, b) =>
            string.Compare(a.Display, b.Display, StringComparison.OrdinalIgnoreCase));

        sb.Append(",\"scene\":").Append(Snapshot.Quote(scene));
        sb.Append(",\"items\":[");
        for (int i = 0; i < entries.Count; i++)
        {
            if (i > 0) sb.Append(',');
            SceneItemEntry entry = entries[i];
            sb.Append('{');
            sb.Append("\"name\":").Append(Snapshot.Quote(entry.Name));
            sb.Append(",\"display\":").Append(Snapshot.Quote(entry.Display));
            sb.Append(",\"x\":").Append(entry.X.ToString("0.00", System.Globalization.CultureInfo.InvariantCulture));
            sb.Append(",\"y\":").Append(entry.Y.ToString("0.00", System.Globalization.CultureInfo.InvariantCulture));
            sb.Append(",\"collected\":").Append(entry.Collected ? "true" : "false");
            sb.Append('}');
        }
        sb.Append("]}");
        return sb.ToString();
    }

    private static List<CollectableItem> GetItems(CollectableItemManager manager)
    {
        if (_itemListCache == null)
        {
            _itemListCache = new List<CollectableItem>();
            foreach (CollectableItem item in manager.GetAllCollectables())
            {
                if (item != null)
                {
                    _itemListCache.Add(item);
                }
            }
        }

        return _itemListCache;
    }

    private static ItemMeta GetMeta(CollectableItem item)
    {
        string name = item.name;
        if (MetaCache.TryGetValue(name, out ItemMeta cached))
        {
            return cached;
        }

        string rawDisplay = Safe(() => item.GetDisplayName(CollectableItem.ReadSource.Inventory), name);
        bool validDisplay = !string.IsNullOrEmpty(rawDisplay) &&
                            !rawDisplay.StartsWith("!!", StringComparison.Ordinal);
        string rawDescription = Safe(() => item.GetDescription(CollectableItem.ReadSource.Inventory), string.Empty);
        if (rawDescription.StartsWith("!!", StringComparison.Ordinal))
        {
            rawDescription = string.Empty;
        }

        bool unique = Safe(() => item.IsUnique, false);

        var meta = new ItemMeta
        {
            Display = validDisplay ? Tools.CleanRichText(rawDisplay) : name,
            Description = Tools.CleanRichText(rawDescription),
            ValidDisplay = validDisplay,
            Unique = unique,
        };
        MetaCache[name] = meta;
        return meta;
    }

    private static T Safe<T>(Func<T> getter, T fallback)
    {
        try
        {
            return getter();
        }
        catch
        {
            return fallback;
        }
    }

    private sealed class ItemMeta
    {
        public string Display;
        public string Description;
        public bool ValidDisplay;
        public bool Unique;
    }

    private sealed class FleaEntry
    {
        public string Field;
        public string Scene;
        public bool Collected;
    }

    private sealed class ItemEntry
    {
        public string Name;
        public string Display;
        public string Description;
        public int Amount;
        public bool Unique;
        public bool AtMax;
        public bool Collected;
        public bool Deposited;
    }

    private sealed class SceneItemEntry
    {
        public string Name;
        public string Display;
        public float X;
        public float Y;
        public bool Collected;
    }
}
