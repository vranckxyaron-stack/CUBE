module Bot
export bot_opl

#   BOT.JL
#   AUTOMATISCHE OPLOSSER
#
#
# Doel figuur(4×4 grid):
#
#   X  X  X  X      (1,4)
#   0  0  0  X
#   0  0  0  0      (3,4)
#   0  0  0  X      (4,1) tot (4,4) in makie is dit omgekeerd
#
# Redenering:
#  
# STAP 1) Vul rij 4 kolom voor kolom (1..4)
#           - Check of er kleuren missen in rij 4
#           - Check of er in de kolommen van de missende plaatsen kleuren zitten
#           - Zo ja: breng het naar rij 4 via loodrecht_algoritme
#           - Zo nee: check of er op (2,4) een kleur zit, die moet daar toch weg. 
#             (het is veiliger om die weg te brengen om niet teveel in rij 4 en kolom 4 te komen)
#             Check daarna of er in het 'veilige' 3x3 grid nog kleuren liggen om die te gaan halen
#             Daarna is er geen andere mogelijkheid dan dat er kleuren op de kubus zitten. gaat het hele 3x3 grid af om die af te schudden
#
# STAP2)    Zet (3,4) en (1,4) goed op hun plaats door dezelfde stappenplan toe te passen als bij het maken van rij 4. 
#           Eerst checken of er toch geen kleur op (2,4) staat, dan checken of er nog kleuren in het 3x3 grid staan (rij 1-3, kolom 1-3) en zo niet, weer de kleuren afschudden.
#
# STAP 3)   De kubus doet een finale sweep waarmee het spel wordt opgelost. Hij gaat naar (1,4) rechtsonder en rolt alles af tot (4,1) 
#           Op die positie is het spel gewonnen.

mutable struct Cube
    bottom::Int
    back::Int
    top::Int
    front::Int
    left::Int
    right::Int
end

mutable struct State
    kubus::Cube
    row::Int
    col::Int
    moves::Int
end

""" Als je een richting invoert, laat de functie de kubus bewegen in de game """
# move! gecombineerd met de animatie, ipv van toetsen neemt de functie strings
function move_animatie!(state::State, g::Matrix{Int}, direction::String)
    oude_col   = state.col
    oude_row   = state.row
    oude_kubus = kopieer_state(state).kubus #na move verandert de state, maar animatie heeft nog de oude state nodig
    move!(state, g, direction)
    animatie_bezig[] = true
    @async begin
        animeer_rol!(oude_col, oude_row, direction, oude_kubus)
        herlaad_scherm!()
        animatie_bezig[] = false
    end
end
 
"""geen nieuwe updates terwijl de animatie bezig is"""
function wacht()
    while animatie_bezig[]
        sleep(0.1)
    end
end
 
#############################################################################################
 
""" Basisfunctie om de kubus naar een bepaald doel te laten bewegen
    Begint eerst met verticale bewegingen""" # omdat we eerst rij 4 maken, dat is veiliger. Anders kunnen algoritmes het patroon per ongeluk kapot maken
function waze(state::State, g::Matrix{Int}, doel_r::Int, doel_c::Int; delay=0.25)
    while state.row < doel_r
        move_animatie!(state, g, "down"); wacht()
    end
    while state.row > doel_r
        move_animatie!(state, g, "up"); wacht()
    end
    while state.col < doel_c
        move_animatie!(state, g, "right"); wacht()
    end
    while state.col > doel_c
        move_animatie!(state, g, "left"); wacht()
    end
end
 
#############################################################################################
# controle functies (voor while loops)
 
"""Controleert of het doelpatroon volledig is bereikt."""
function is_compleet(g::Matrix{Int})::Bool
    
return all(g[4, 1:4] .!= 0) &&
           g[3,4] != 0 &&
           g[1,4] != 0
 
end
 
"""Controleert of rij 4 volledig gevuld is (alle niet-nul)."""
function rij4_compleet(g::Matrix{Int})::Bool
    return all(g[4, 1:4] .!= 0)
end
 
 
#############################################################################################
# 'zoek' functies
 
"""Zoekt de eerste niet-lege cel in kolom `c` (rijen 1-3) en geeft de rij terug. Retourneert 0 als het leeg is."""
function vind_kleur_in_kolom(g::Matrix{Int}, c::Int)::Int
    if c == 0 #voor in de functie hieronder
        return 0
    end
 
    for r in 3:-1:1
        if g[r, c] != 0
            return r
        end
    end
    return 0
end
 
""" returnt 1ste beste lege plek in rij 4"""
function gat_rij4(g::Matrix{Int})
    for col in 1:4
        if g[4, col] == 0
            return col
        end
    end
end

""" checkt of er nog ergens op rij 1-3 en kol 1-3 kleuren zijn, 
zo ja: return coordinaten kleur
zo nee: return (0,0) """
function kleur_in_3x3(g::Matrix{Int})::Tuple{Int, Int}
    for r in 3:-1:1
        for c in 1:3
            if g[r, c] != 0
                return (r, c)
            end
        end
    end
    return (0, 0)
end
#############################################################################################
# Algoritme functies
 
"""Loodrecht algoritme: breng kleur van (r, c) naar rij 4 in dezelfde kolom.
  - Ga naar (r, c)
  - Rol één kolom opzij (left/right afhankelijk van positie)
  - Rol naar beneden tot rij 4
  - Rol terug naar originele kolom (zet kleur af)
  - Rol weer opzij (leg origineel kleur terug af in rij 4, zodat we het patroon niet kapotmaken)
"""
function loodrecht_rij4(state::State, g::Matrix{Int}, r::Int, c::Int)
    # Bepaal opzijrichting: links als c > 2, rechts als c < 2, c=2 kan beide
    
if c == 1
    opzij_col = c + 1
else
    opzij_col = c - 1
end
    waze(state, g, r, c); sleep(0.1)  # Stap 1: Ga naar kleur
    
    waze(state, g, r, opzij_col); sleep(0.1)  # Stap 2: Rol opzij
    
    waze(state, g, 4, opzij_col); sleep(0.1) # Stap 3: Rol naar beneden tot rij 4
    
    waze(state, g, 4, c); sleep(0.1) # Stap 4: Rol terug naar originele kolom (zet kleur af in rij 4)
    
    waze(state, g, 4, opzij_col); sleep(0.1)  # Stap 5: Rol opzij om eventuele andere kleur op te pikken
end

""" functie gaat een kleur halen en zet hem op de juiste plaats neer, algemene versie van loodrecht_rij4 """ #vervangen???
function loodrecht_algoritme(state::State, g::Matrix{Int}, r_kleur,k_kleur, r_doel,k_doel)
    waze(state, g, r_kleur,k_kleur)
 
    if r_kleur != 1 && k_doel != 1
        rij_kleur_opzij = r_kleur -1
    else
        rij_kleur_opzij = r_kleur + 1
    end

    if k_doel != 1
        kolom_doel_opzij = k_doel -1

    else 
        kolom_doel_opzij = k_doel + 1
    end

    waze(state, g, rij_kleur_opzij,k_kleur);    sleep(0.1)  #zelfde sequentie als loodrecht rij4, maar nu altijd eerst de kolom, dan de rij
    waze(state, g, rij_kleur_opzij,k_doel);     sleep(0.1) 
    waze(state, g, r_kleur,k_doel);             sleep(0.1)
    waze(state, g, r_kleur,kolom_doel_opzij);   sleep(0.1)
    waze(state, g, r_kleur,k_doel);             sleep(0.1)
    waze(state, g, r_kleur,kolom_doel_opzij);   sleep(0.1)
    waze(state, g, r_doel, kolom_doel_opzij);   sleep(0.1)
    waze(state, g, r_doel, k_doel);             sleep(0.1)
    waze(state, g, r_doel, kolom_doel_opzij);   sleep(0.1)
end
 
 
"""Zet alle kleuren af die op de kubus zitten."""
function kubus_leegmaken(state::State, g::Matrix{Int})
    waze(state, g, 1,1); sleep(0.1)
    waze(state, g, 1,3); sleep(0.1)
    #waze(2,3); sleep(0.1)
    waze(state, g, 2,1); sleep(0.1)
    # waze(3,1); sleep(0.1)
    waze(state, g, 3,3); sleep(0.1)
end
 
#############################################################################################
# functies om rij 4 te maken
 
"""Vul rij 4 door lege plekken te vinden en kleuren uit kolommen te halen. Na deze functie is het niet zeker dat rij 4 is gevuld"""
 
function vul_rij4_loodrecht(state::State, g::Matrix{Int})
    for col in 1:4
        kleur = g[4, col]
        rij = vind_kleur_in_kolom(g, col)
 
        if kleur == 0 && rij != 0
            loodrecht_rij4(state, g, rij, col)
        end
    end
end
 
""" algoritme om de kleur op (2,4) er 'veilig' uit te halen"""
function extract_2_4(state::State, g::Matrix{Int}) #waze(3,3)
    waze(state, g, 1,4); sleep(0.1)
    waze(state, g, 2,4); sleep(0.1)
    waze(state, g, 1,4); sleep(0.1)
end
 

 
""" alles samen om rij 4 te maken: eerst loodrecht algoritme, dan eventueel (2,4) halen, dan kleur halen in 3x3
anders 'schudt' de kubus zijn kleuren af op het 3x3 grid """
function maak_rij4(state::State, g::Matrix{Int})
vul_rij4_loodrecht(state, g)
 
    while !rij4_compleet(g)
 
        if g[2,4] !=0
           extract_2_4(state, g)
           waze(state, g, 1,gat_rij4(g)); sleep(0.1)
           waze(state, g, 2,gat_rij4(g)); sleep(0.1)
           waze(state, g, 1,gat_rij4(g)); sleep(0.1)
           loodrecht_rij4(state, g, 2,gat_rij4(g))
 
        elseif kleur_in_3x3(g) != (0,0)
            rij, kol = kleur_in_3x3(g)
 
            loodrecht_algoritme(state, g, rij, kol, 4, gat_rij4(g))
 
        else #bewegingen om eventuele kleuren af te schudden ( zal niet vaak gebeuren)
            kubus_leegmaken(state, g)
        end
        vul_rij4_loodrecht(state, g) 
        # Nog eens voor de zekerheid, kan geen kwaad om eens te veel te zetten. 
        # Als er geen loodrechte kleuren meer zijn, zal kubus niets doen. Wie weet is er bij de andere handelingen toch een kleur afgekomen.
    end    
 
end
 
#############################################################################################
 
""" functies om kolom 4 te maken (kleur op (1,4) en op (3,4))"""
function maak_kol4(state::State, g::Matrix{Int})
    while !is_compleet(g) # doen tot patroon af is
    if g[2,4] !=0 && g[3,4] == 0
        wacht();
        waze(state, g, 2,4); sleep(0.1)
        waze(state, g, 2,3); sleep(0.1)
        waze(state, g, 3,3); sleep(0.1)
        waze(state, g, 3,4); sleep(0.1)
        waze(state, g, 3,3); sleep(0.1)
 
    elseif g[2,4] !=0 && g[1,4] == 0
        wacht();
        waze(state, g, 2,4); sleep(0.1)
        waze(state, g, 2,3); sleep(0.1)
        waze(state, g, 1,3); sleep(0.1)
        waze(state, g, 1,4); sleep(0.1)
        waze(state, g, 1,3); sleep(0.1)
 
    elseif kleur_in_3x3(g) != (0,0)
        rij, kol = kleur_in_3x3(g)
 
        if g[3,4] == 0
            loodrecht_algoritme(state, g, rij, kol, 3, 4)
        else
             loodrecht_algoritme(state, g, rij, kol, 1, 4)
        end
    else
        kubus_leegmaken(state, g)
    end
    sleep(0.2)
end
end
 
#############################################################################################
 
""" functie die figuur afrolt"""
function final_sweep(state::State, g::Matrix{Int})
    waze(state, g, 1,4); sleep(0.1)
    waze(state, g, 4,1)
    win_check(state, g)
end
 
""" functie die de subfuncties aanroept om volledige game te maken """
function bot_opl(state::State, g::Matrix{Int})
maak_rij4(state, g)
maak_kol4(state, g)
final_sweep(state, g)
end

end