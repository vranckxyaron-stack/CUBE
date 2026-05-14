###############################
# logica.jl — Spellogica
###############################


using Random, Serialization, Observables

# Datastructuren

# Houdt bij welke kleur (1-6) op elke zijde van de kubus zit. 0 = leeg.
mutable struct Cube
    bottom::Int
    back::Int
    top::Int
    front::Int
    left::Int
    right::Int
end

# De volledige spelstate op een bepaald moment. (zonder grid)
mutable struct State
    kubus::Cube
    row::Int
    col::Int
    moves::Int
end

# Instellingen vanuit UI1

# Gebruik de keuzes van de speler als die al gemaakt zijn, anders standaard waarden.
if isdefined(Main, :gekozen_gridsize)
    grid_size = Main.gekozen_gridsize[]
else
    grid_size = 4
end

if isdefined(Main, :gekozen_kleur)
    kleur = Main.gekozen_kleur[]
else
    kleur = :green
end

# Alle zes kleur verwijzen naar dezelfde kleur. 0 is altijd wit.
kleurmap = Dict(
    0 => :white,
    1 => kleur, 2 => kleur, 3 => kleur,
    4 => kleur, 5 => kleur, 6 => kleur)

const n_kleuren = 6

# Bord aanmaken

"""Maakt een leeg bord en plaatst `n_kleuren` gekleurde vakjes op willekeurige posities."""
function maak_grid()
    bord = zeros(Int, grid_size, grid_size)
    kleur_teller = 1

    while kleur_teller <= n_kleuren
        r = rand(1:grid_size)
        c = rand(1:grid_size)
        if bord[r, c] == 0
            bord[r, c] = kleur_teller
            kleur_teller += 1
        end
    end

    return bord
end



"""
Kiest een willekeurige niet gekleurde cel als startpositie en geeft een `State` terug
met een volledig lege kubus (alle zijden 0) en zettenteller 0.
"""
function maak_startpositie(g::Matrix{Int})
    r = rand(1:grid_size)
    c = rand(1:grid_size)

    while g[r, c] != 0
        r = rand(1:grid_size)
        c = rand(1:grid_size)
    end

    return State(Cube(0, 0, 0, 0, 0, 0), r, c, 0)
end

"""
Maakt een kopie van een `State` inclusief de kubus.
Nodig voor undo/redo zodat elke history entry onafhankelijk is.
"""
function kopieer_state(state::State)
    kubus_kopie = Cube(
        state.kubus.bottom, state.kubus.back,  state.kubus.top,
        state.kubus.front,  state.kubus.left,  state.kubus.right,
    )
    return State(kubus_kopie, state.row, state.col, state.moves)
end

#  Kubusoriëntatie bijhouden
#
# Bij elke rolbeweging schuiven de zes zijden door. Elke functie geeft een
# NIEUWE Cube terug met de zijden in de juiste volgorde na die rolrichting.


"""Geeft een nieuwe `Cube` terug met de oriëntatie na een rol naar beneden (hogere rij)."""
function roll_down(c::Cube)
    return Cube(c.back, c.top, c.front, c.bottom, c.left, c.right)
end

"""Geeft een nieuwe `Cube` terug met de oriëntatie na een rol naar boven (lagere rij)."""
function roll_up(c::Cube)
    return Cube(c.front, c.bottom, c.back, c.top, c.left, c.right)
end

"""Geeft een nieuwe `Cube` terug met de oriëntatie na een rol naar rechts."""
function roll_right(c::Cube)
    return Cube(c.left, c.back, c.right, c.front, c.top, c.bottom)
end

"""Geeft een nieuwe `Cube` terug met de oriëntatie na een rol naar links."""
function roll_left(c::Cube)
    return Cube(c.right, c.back, c.left, c.front, c.bottom, c.top)
end

"""Kiest de juiste rol-functie op basis van `direction` en geeft de nieuwe kubusoriëntatie terug. Algemene roll functie."""
function roll(c::Cube, direction::String)
    if direction == "up"
        return roll_up(c)
    elseif direction == "down"
        return roll_down(c)
    elseif direction == "right"
        return roll_right(c)
    elseif direction == "left"
        return roll_left(c)
    end
end

#  Animatiehulpfuncties 
#
# Deze functies zijn puur wiskundig en weten niets van GLMakie.
# Ze berekenen de rotatie-as en het draaipunt voor de animatie in UI2.jl.

"""
Geeft de rotatie-as terug als `(ax, ay, az)` voor een rolbeweging in `direction`.
Right/Left bewegen langs X → roteer om Y-as. Up/Down langs Y → roteer om X-as.
Het teken volgt de rechterhandregel voor de juiste draairichting.
"""
function roll_axis(direction::String)
    if direction == "right"
        return (0.0, 1.0, 0.0)         # vec [0, 1, 0] via rechterhandregel -> rotatie om y-as naar rechts
    elseif direction == "left"
        return (0.0, -1.0, 0.0)
    elseif direction == "up"
        return (1.0, 0.0, 0.0)
    elseif direction == "down"
        return (-1.0, 0.0, 0.0)
    end
    return (0.0, 1.0, 0.0)
end

"""
Geeft het draaipunt terug als `(px, py, pz)`: de rand van het huidige vakje is
waarover de kubus kantelt bij een stap in `direction`. `col` en `row`.
"""
function roll_pivot(col::Int, row::Int, direction::String)
    x = Float64(col - 1)   # linker x-rand van het huidige vakje, grid is 1-4, coordinaten zin 0-3
    y = Float64(row - 1)   # onder  y-rand van het huidige vakje, =

    if direction == "right"
        return (x + 1.0, y + 0.5, 0.0) # pivoteer punt, in het midden van de rol as
    elseif direction == "left"
        return (x, y + 0.5, 0.0)
    elseif direction == "up"
        # "up" = rij-1 → pivot aan de onderrand (kleinste y)
        return (x + 0.5, y, 0.0)
    elseif direction == "down"
        # "down" = rij+1 → pivot aan de bovenrand
        return (x + 0.5, y + 1.0, 0.0)
    end
    return (x + 1.0, y + 0.5, 0.0)
end

#  Spelregels

"""Geeft `true` terug als de kubus het bord zou verlaten bij een stap in `direction`."""
function check_border(state::State, direction::String)
    if direction == "up" && state.row == 1
        return true
    end
    if direction == "down" && state.row == grid_size
        return true
    end
    if direction == "left" && state.col == 1
        return true
    end
    if direction == "right" && state.col == grid_size
        return true
    end
    return false
end

"""
Wisselt de kleur tussen de onderkant van de kubus en het vakje eronder.
Lege onderkant op gekleurd vakje → kubus pikt op. 
Gekleurde onderkant op leeg vakje → kubus zet neer (alleen als er nog minstens één kleur op het bord ligt).
"""
function swap_color!(state::State, g::Matrix{Int})
    tile = g[state.row, state.col]

    if tile != 0 && state.kubus.bottom == 0
        state.kubus.bottom = tile
        g[state.row, state.col] = 0

    elseif tile == 0 && state.kubus.bottom != 0 && sum(g) > 0 # alleen neerzetten als er nog minstens 1 kleur op het bord ligt
        g[state.row, state.col] = state.kubus.bottom
        state.kubus.bottom = 0
    end
end

"""
Verhoogt de zettenteller met 1, maar alleen als het spel nog niet gewonnen is.
Werkt ook de `moves_obs` Observable bij zodat de UI automatisch bijwerkt.
"""
function move_count!(state::State, g::Matrix{Int})
    if sum(g) != 0
        state.moves += 1
    end
    moves_obs[] = state.moves
end

# Globale scorelijst als Observable zodat de UI reageert bij een nieuwe score.
scores = Observable(Int[])

"""
Controleert of alle gekleurde vakjes van het bord zijn (`sum(grid) == 0`).
Geeft `true` terug als gewonnen en voegt de score toe aan de lijst.
Dubbels worden overgeslagen zodat undo/redo geen extra scores aanmaakt.
"""
function win_check(state::State, g::Matrix{Int})
    if sum(g) != 0
        return false
    end

    if !(state.moves in scores[]) # zet alleen scores in de highscore als ze er nog niet in zat
        push!(scores[], state.moves)
        notify(scores)
    end

    return true
end

"""
Voert een volledige zet uit in `direction`: controleert de rand, verplaatst de kubus,
past oriëntatie aan, telt de zet en wisselt de kleur.
Geeft `nothing` terug als de zet ongeldig was, anders een Bool, true = gewonnen, false = nog niet
"""
function move!(state::State, g::Matrix{Int}, direction::String)
    if check_border(state, direction)
        return nothing
    end

    if direction == "up"
        state.row -= 1
    elseif direction == "down"
        state.row += 1
    elseif direction == "left"
        state.col -= 1
    elseif direction == "right"
        state.col += 1
    end

    state.kubus = roll(state.kubus, direction)
    move_count!(state, g)
    swap_color!(state, g)
    return win_check(state, g)
end