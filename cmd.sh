cd ~/rank
cat > FoxRank.cs <<'EOF'
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using Impostor.Api.Events.Managers;
using Impostor.Api.Innersloth.Customization;
using System.Collections.Concurrent;
using System.Text.Json;
using System.Threading.Tasks;
using Impostor.Api.Events;
using Impostor.Api.Events.Player;
using Impostor.Api.Games;
using Impostor.Api.Net.Inner.Objects;
using Impostor.Api.Plugins;

[ImpostorPlugin("br.foxland.rank")]
public class FoxRank : PluginBase
{
    private readonly IEventManager _events;
    private IDisposable? _registro;
    public FoxRank(IEventManager events) => _events = events;
    public override ValueTask EnableAsync()
    {
        _registro = _events.RegisterListener(new Ouvinte());
        return default;
    }
    public override ValueTask DisableAsync()
    {
        _registro?.Dispose();
        return default;
    }
}

public class Ouvinte : IEventListener
{
    private const string Arquivo = "/root/foxland_rank.json";
    private readonly object _trava = new();
    private readonly ConcurrentDictionary<IGame, List<IInnerPlayerInfo>> _partidas = new();
    private readonly Dictionary<string, int> _pontos = File.Exists(Arquivo)
        ? JsonSerializer.Deserialize<Dictionary<string, int>>(File.ReadAllText(Arquivo))!
        : new();

    [EventListener]
    public void Comecou(IGameStartedEvent e)
    {
        var lista = new List<IInnerPlayerInfo>();
        foreach (var p in e.Game.Players)
        {
            var info = p.Character?.PlayerInfo;
            if (info != null) lista.Add(info);
        }
        _partidas[e.Game] = lista;
    }

    [EventListener]
    public void Acabou(IGameEndedEvent e)
    {
        if (!_partidas.TryRemove(e.Game, out var lista)) return;
        var motivo = e.GameOverReason.ToString();
        if (motivo.Contains("Disconnect")) return;
        var impostorGanhou = motivo.Contains("Impostor");
        lock (_trava)
        {
            foreach (var j in lista)
            {
                if (j.IsImpostor != impostorGanhou) continue;
                _pontos.TryGetValue(Limpo(j.PlayerName), out var atual);
                _pontos[Limpo(j.PlayerName)] = atual + (impostorGanhou ? 2 : 1);
            }
            File.WriteAllText(Arquivo, JsonSerializer.Serialize(_pontos));
        }
    }

    private static readonly Dictionary<string, (string Hex, string Jogo)> Cores = new()
    {
        ["vermelho"] = ("#FF0000", "Red"), ["azul"] = ("#2060FF", "Blue"), ["verde"] = ("#20C040", "Green"),
        ["rosa"] = ("#FF60C0", "Pink"), ["laranja"] = ("#FF8A00", "Orange"), ["amarelo"] = ("#FFE000", "Yellow"),
        ["preto"] = ("#000000", "Black"), ["branco"] = ("#FFFFFF", "White"), ["roxo"] = ("#9040E0", "Purple"),
        ["marrom"] = ("#80502A", "Brown"), ["ciano"] = ("#30FFFF", "Cyan"), ["lima"] = ("#60FF30", "Lime"),
    };

    private static string Limpo(string nome) => Regex.Replace(nome, "<.*?>", "");

    private static bool Dono(IInnerPlayerControl p) =>
        File.Exists("/root/dono.txt") &&
        !string.IsNullOrEmpty(p.PlayerInfo?.FriendCode) &&
        string.Equals(File.ReadAllText("/root/dono.txt").Trim(), p.PlayerInfo!.FriendCode, StringComparison.OrdinalIgnoreCase);

    [EventListener]
    public async ValueTask Chat(IPlayerChatEvent e)
    {
        var partes = e.Message.Trim().ToLower().Split(' ', StringSplitOptions.RemoveEmptyEntries);
        if (partes.Length == 0 || !partes[0].StartsWith("/")) return;
        var p = e.PlayerControl;
        var nome = Limpo(p.PlayerInfo?.PlayerName ?? "");
        var arg = partes.Length > 1 ? partes[1] : "";
        var linhas = new List<string>();
        switch (partes[0])
        {
            case "/help":
                linhas.Add("/rank /nivel /site /boneco cor");
                if (Dono(p)) linhas.Add("/cor cor (so voce)");
                break;
            case "/site":
                linhas.Add("smurfzin2.github.io/Fox-Land");
                break;
            case "/nivel":
                int pts;
                lock (_trava) _pontos.TryGetValue(nome, out pts);
                linhas.Add($"Nivel {pts / 10 + 1} ({pts} pts)");
                break;
            case "/rank":
                lock (_trava)
                {
                    var ordem = _pontos.OrderByDescending(x => x.Value).ToList();
                    for (var i = 0; i < Math.Min(3, ordem.Count); i++)
                        linhas.Add($"#{i + 1} {ordem[i].Key}: {ordem[i].Value} pts");
                    var pos = ordem.FindIndex(x => x.Key == nome);
                    linhas.Add(pos < 0 ? "Voce ainda nao tem pontos" : $"Voce: #{pos + 1} com {ordem[pos].Value} pts");
                }
                break;
            case "/boneco":
                if (Cores.TryGetValue(arg, out var c) && Enum.TryParse<ColorType>(c.Jogo, true, out var tipo))
                    await p.SetColorAsync(tipo);
                else linhas.Add("Ex: /boneco azul");
                break;
            case "/cor":
                if (!Dono(p)) linhas.Add("So o dono pode usar /cor");
                else if (Cores.TryGetValue(arg, out var n))
                    await p.SetNameAsync($"<color={n.Hex}>{nome}</color>");
                else linhas.Add("Ex: /cor vermelho");
                break;
            default:
                return;
        }
        e.IsCancelled = true;
        if (linhas.Count > 0) await p.SendChatToPlayerAsync(string.Join("\n", linhas));
    }
}
EOF
DOTNET_GCHeapHardLimit=1C0000000 dotnet build -c Release && cp bin/Release/net10.0/FoxRank.dll ~/novo/plugins/ && echo COMANDOS PRONTOS
