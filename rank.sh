mkdir -p ~/rank && cd ~/rank
cat > FoxRank.csproj <<'EOF'
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <TargetFramework>net10.0</TargetFramework>
    <Nullable>enable</Nullable>
  </PropertyGroup>
  <ItemGroup>
    <PackageReference Include="Impostor.Api" Version="1.10.10" />
  </ItemGroup>
</Project>
EOF
cat > FoxRank.cs <<'EOF'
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
                _pontos.TryGetValue(j.PlayerName, out var atual);
                _pontos[j.PlayerName] = atual + (impostorGanhou ? 2 : 1);
            }
            File.WriteAllText(Arquivo, JsonSerializer.Serialize(_pontos));
        }
    }

    [EventListener]
    public async ValueTask Chat(IPlayerChatEvent e)
    {
        if (e.Message.Trim().ToLower() != "/rank") return;
        e.IsCancelled = true;
        var nome = e.PlayerControl.PlayerInfo?.PlayerName ?? "";
        var linhas = new List<string>();
        lock (_trava)
        {
            var ordem = _pontos.OrderByDescending(x => x.Value).ToList();
            for (var i = 0; i < Math.Min(3, ordem.Count); i++)
                linhas.Add($"#{i + 1} {ordem[i].Key}: {ordem[i].Value} pts");
            var pos = ordem.FindIndex(x => x.Key == nome);
            linhas.Add(pos < 0 ? "Voce ainda nao tem pontos" : $"Voce: #{pos + 1} com {ordem[pos].Value} pts");
        }
        await e.PlayerControl.SendChatToPlayerAsync(string.Join("\n", linhas));
    }
}
EOF
sed -i '1i using System;\nusing System.Collections.Generic;\nusing System.IO;\nusing System.Linq;' FoxRank.cs
DOTNET_GCHeapHardLimit=1C0000000 dotnet build -c Release && mkdir -p ~/novo/plugins && cp bin/Release/net10.0/FoxRank.dll ~/novo/plugins/ && echo PLUGIN PRONTO
