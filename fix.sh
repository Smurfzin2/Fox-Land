cd ~/rank || exit 1
sed -i '/private static bool Dono/,/StringComparison.OrdinalIgnoreCase);/c\
    private static readonly HashSet<IClientPlayer> Donos = new();\
    private static bool Dono(IClientPlayer c) => Donos.Contains(c);' FoxRank.cs
sed -i 's/Dono(p)/Dono(e.ClientPlayer)/g' FoxRank.cs
sed -i '/case "\/help":/i\
            case "/dono":\
                if (File.Exists("/root/dono.txt") \&\& arg == File.ReadAllText("/root/dono.txt").Trim().ToLower())\
                {\
                    Donos.Add(e.ClientPlayer);\
                    linhas.Add("Voce agora e o dono");\
                }\
                else linhas.Add("Senha errada");\
                break;' FoxRank.cs
sed -i '1i using Impostor.Api.Net;' FoxRank.cs
DOTNET_GCHeapHardLimit=1C0000000 dotnet build -c Release && cp bin/Release/net10.0/FoxRank.dll ~/novo/plugins/ && echo CONSERTADO
