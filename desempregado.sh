mkdir -p ~/desemp && cd ~/desemp
cat > Desempregado.csproj <<'EOF'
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
cat > Desempregado.cs <<'EOF'
using System;
using System.Collections.Concurrent;
using System.Linq;
using System.Threading.Tasks;
using Impostor.Api.Events;
using Impostor.Api.Events.Meeting;
using Impostor.Api.Events.Player;
using Impostor.Api.Games;
using Impostor.Api.Net.Inner.Objects;
using Impostor.Api.Plugins;

[ImpostorPlugin("br.foxland.desempregado")]
public class Desempregado : PluginBase
{
    private readonly IEventManager _events;
    private IDisposable? _registro;
    public Desempregado(IEventManager events) => _events = events;
    public override ValueTask EnableAsync()
    {
        _registro = _events.RegisterListener(new Funcao());
        return default;
    }
    public override ValueTask DisableAsync()
    {
        _registro?.Dispose();
        return default;
    }
}

public class Vaga
{
    public IInnerPlayerControl? Quem;
    public bool Empregado;
    public IInnerPlayerControl? Xerife;
    public bool Atirou;
    public bool EmReuniao;
}

public class Funcao : IEventListener
{
    private readonly ConcurrentDictionary<IGame, Vaga> _partidas = new();
    private readonly ConcurrentDictionary<IGame, string> _resultado = new();
    private const string Aviso = "Voce e o DESEMPREGADO! Nao faca tarefas e sobreviva.";

    private const string AvisoXerife = "Voce e o XERIFE! 1 tiro. Na reuniao: /atirar nome. Se errar, voce morre.";

    [EventListener]
    public void Comecou(IGameStartedEvent e)
    {
        var vaga = new Vaga();
        _partidas[e.Game] = vaga;
        _ = Sortear(e.Game, vaga);
    }

    private async Task Sortear(IGame game, Vaga vaga)
    {
        try
        {
            await Task.Delay(8000);
            var lista = game.Players
                .Select(p => p.Character)
                .Where(c => c != null && c.PlayerInfo != null && !c.PlayerInfo.IsImpostor)
                .ToList();
            if (lista.Count == 0) return;
            vaga.Quem = lista[Random.Shared.Next(lista.Count)];
            await vaga.Quem!.SendChatToPlayerAsync(Aviso);
            lista.Remove(vaga.Quem);
            if (lista.Count == 0) return;
            vaga.Xerife = lista[Random.Shared.Next(lista.Count)];
            await vaga.Xerife!.SendChatToPlayerAsync(AvisoXerife);
        }
        catch (Exception ex) { Console.WriteLine("Desempregado: " + ex.Message); }
    }

    [EventListener]
    public async ValueTask Reuniao(IMeetingStartedEvent e)
    {
        if (!_partidas.TryGetValue(e.Game, out var v)) return;
        v.EmReuniao = true;
        if (v.Quem != null && !v.Empregado)
            await v.Quem.SendChatToPlayerAsync(Aviso);
        if (v.Xerife != null && !v.Atirou)
            await v.Xerife.SendChatToPlayerAsync(AvisoXerife);
    }

    [EventListener]
    public void FimReuniao(IMeetingEndedEvent e)
    {
        if (_partidas.TryGetValue(e.Game, out var v)) v.EmReuniao = false;
    }

    private async ValueTask Atirar(IGame game, IInnerPlayerControl quem, string nome)
    {
        if (!_partidas.TryGetValue(game, out var v) || v.Xerife != quem)
        {
            await quem.SendChatToPlayerAsync("Voce nao e o Xerife");
            return;
        }
        if (v.Atirou || !v.EmReuniao || quem.PlayerInfo == null || quem.PlayerInfo.IsDead)
        {
            await quem.SendChatToPlayerAsync("Voce nao pode atirar agora");
            return;
        }
        var alvo = game.Players.Select(p => p.Character).FirstOrDefault(c =>
            c != null && c != quem && c.PlayerInfo != null && !c.PlayerInfo.IsDead &&
            string.Equals(c.PlayerInfo.PlayerName.Trim(), nome, StringComparison.OrdinalIgnoreCase));
        if (alvo == null)
        {
            await quem.SendChatToPlayerAsync("Nome nao encontrado. O tiro continua com voce.");
            return;
        }
        v.Atirou = true;
        if (alvo.PlayerInfo!.IsImpostor)
        {
            await alvo.SetExiledAsync();
            await quem.SendChatToPlayerAsync("Acertou! Era impostor.");
        }
        else
        {
            await quem.SendChatToPlayerAsync("Errou! Voce morreu.");
            await quem.SetExiledAsync();
        }
    }

    [EventListener]
    public async ValueTask Tarefa(IPlayerCompletedTaskEvent e)
    {
        if (_partidas.TryGetValue(e.Game, out var v) && !v.Empregado && v.Quem == e.PlayerControl)
        {
            v.Empregado = true;
            await e.PlayerControl.SendChatToPlayerAsync("Voce arrumou um emprego! Perdeu a funcao.");
        }
    }

    [EventListener]
    public void Acabou(IGameEndedEvent e)
    {
        if (!_partidas.TryRemove(e.Game, out var v)) return;
        var info = v.Quem?.PlayerInfo;
        if (info == null) return;
        var ganhou = !v.Empregado && !info.IsDead;
        _resultado[e.Game] = info.PlayerName + (ganhou
            ? " era o Desempregado e VENCEU!"
            : " era o Desempregado e perdeu.");
    }

    [EventListener]
    public async ValueTask Chat(IPlayerChatEvent e)
    {
        var msg = e.Message.Trim();
        if (msg.StartsWith("/atirar ", StringComparison.OrdinalIgnoreCase))
        {
            e.IsCancelled = true;
            await Atirar(e.Game, e.PlayerControl, msg.Substring(8).Trim());
            return;
        }
        if (msg.ToLower() != "/vaga") return;
        e.IsCancelled = true;
        var texto = _resultado.TryGetValue(e.Game, out var r) ? r : "Nenhum resultado ainda";
        await e.PlayerControl.SendChatToPlayerAsync(texto);
    }
}
EOF
DOTNET_GCHeapHardLimit=1C0000000 dotnet build -c Release && mkdir -p ~/novo/plugins && cp bin/Release/net10.0/Desempregado.dll ~/novo/plugins/ && echo PLUGIN PRONTO
