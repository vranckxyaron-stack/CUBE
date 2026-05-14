
# UI2.jl Met rolanimatie

 include("logica.jl") 
 include("bot.jl")

using GLMakie, GeometryBasics, LinearAlgebra
using .Bot

#  Animatie-instellingen 
const ANIMATIE_AAN  = true                  #constanten
const ANIMATIE_STAP = 12                    # frames per rolbeweging, meer = vloeiender

# grid maken
grid        = maak_grid()
# Spelstate initialiseren 
state       = maak_startpositie(grid)           

""" kopie van het startbord, nodig voor restart"""
start_grid  = copy(grid)
""" kopie van de start state, nodig voor restart"""
start_state = kopieer_state(state)

history     = [(kopieer_state(state), copy(grid))]
history_idx = Ref(1)                                    # aanpasbare container met waarde 1 (zoals global, maar is geen global)

moves_obs      = Observable(state.moves)

"""wordt naar true verandert tijdens animatie, blokkeert dan toetsinputs zodat er geen nieuwe zet 
kan worden gedaan voordat de animatie klaar is. Wordt terug false aan het einde van de animatie."""
animatie_bezig = Ref(false)                             


# Figuur en 3D-as 
achtergrond = Figure(size = (1200, 1000), backgroundcolor = :black)

ax = Axis3(achtergrond[2, 2])
ax.limits = ((0, grid_size), (0, grid_size), (0, grid_size))

hidespines!(ax)                                                             # verbergt de assenlijnen
for i in (:xticklabelsvisible, :yticklabelsvisible, :zticklabelsvisible,
             :xlabelvisible, :ylabelvisible, :zlabelvisible,
             :xticksvisible,  :yticksvisible,  :zticksvisible,
             :xgridvisible,   :ygridvisible,   :zgridvisible)
    getproperty(ax, i)[] = false                                            # verbergt alle zichtbare elementen van de as, behalve de achtergrondkleur en de mogelijkheid om 3D te roteren
end

# Bord tekenen
# Elke tegel krijgt een eigen Observable voor zijn kleur. Bij een kleurwissel
# wordt enkel die observable bijgewerkt

""" maakt een vector van rijen, waarbij elke rij een vector van Observables is die de kleur van de tegel bijhouden. """
tegel_kleuren = []

# Vul tegel_kleuren met Observables
for r in 1:grid_size
    rij = []
    
    for c in 1:grid_size
        tegel_kleur = kleurmap[grid[r, c]]
        push!(rij, Observable{Any}(tegel_kleur))                                 # maakt een Observable voor de kleur van deze tegel en voeg die toe aan de rij
    end
    
    push!(tegel_kleuren, rij)                                              # voegt de rij van Observables toe aan tegel_kleuren
end


# Teken de tegels
for r in 1:grid_size
    for c in 1:grid_size
        
        # positie in coordinaten (0-3) omgezet van grid (1-4)
        positie = Vec3f(c - 1, r - 1, 0)
        # 1x1 tegel met kleine z component om een balk te maken
        grootte = Vec3f(1, 1, 0.01)
        tegel = Rect3f(positie, grootte)

        # teken tegel met kleur
        mesh!(ax, tegel, color = tegel_kleuren[r][c])
        
        # teken rand
        wireframe!(ax, tegel, color = :black) 
    end
end


"""Werkt alle tegelkleuren bij op basis van de nieuwe kleur aan de tegel gegeven door de kleurmap 
(tegel_kleuren zijn observables, dus we updaten hun waarde, niet de hele tegel)"""
function update_bord!()
    for r in 1:grid_size
        for c in 1:grid_size
            tegel_kleuren[r][c][] = kleurmap[grid[r, c]]
        end
    end
end

# Kubus tekenen
"""Houdt de 6 huidige mesh-objecten bij."""
kubus_plots = []

"""Berekent de 8 hoekpunten van een vlak (dunne rectangle) gegeven beginpunt `orig` en maatvector `grootte`.
Negatieve waarden in `grootte` worden correct verwerkt via minmax"""
function _rect_hoekpunten(orig::Point3f, grootte::Vec3f)
    x0, y0, z0 = orig
    x1, y1, z1 = orig .+ grootte

    xmin, xmax = minmax(x0, x1)
    ymin, ymax = minmax(y0, y1)
    zmin, zmax = minmax(z0, z1)

    return [
        Point3f(xmin, ymin, zmin),   # 1: links-voor-onder
        Point3f(xmax, ymin, zmin),   # 2: rechts-voor-onder
        Point3f(xmax, ymax, zmin),   # 3: rechts-achter-onder
        Point3f(xmin, ymax, zmin),   # 4: links-achter-onder
        Point3f(xmin, ymin, zmax),   # 5: links-voor-boven
        Point3f(xmax, ymin, zmax),   # 6: rechts-voor-boven
        Point3f(xmax, ymax, zmax),   # 7: rechts-achter-boven
        Point3f(xmin, ymax, zmax),   # 8: links-achter-boven
    ]
end

"""Elk kubusvlak is een balk die 6 vlakken heeft, en elk vlak is opgebouwd uit 2 driehoeken"""
const BALK_FACES = [
    GLTriangleFace(1,2,3), GLTriangleFace(1,3,4),   # bodem ->  1 - 2
    GLTriangleFace(5,8,7), GLTriangleFace(5,7,6),   # top       | \ |
    GLTriangleFace(1,5,6), GLTriangleFace(1,6,2),   # voor      4 - 3
    GLTriangleFace(4,3,7), GLTriangleFace(4,7,8),   # achter
    GLTriangleFace(1,4,8), GLTriangleFace(1,8,5),   # links
    GLTriangleFace(2,6,7), GLTriangleFace(2,7,3)]   # rechts

"""Verwijdert de huidige kubusmeshes en tekent een nieuwe kubus op `(col, row)`
met de kleuren uit `cube`. `R` is een optionele 4×4 rotatiematrix voor de animatie."""
function teken_kubus!(col::Int, row::Int, cube::Cube; R::Union{Matrix{Float32}, Nothing} = nothing)
    for p in kubus_plots
        delete!(ax, p)
    end
    empty!(kubus_plots)

    ox = Float32(col - 1)
    oy = Float32(row - 1)

    # Zes zijden: beginpunt, maatvektor en kleur.
    zijden = [
        (Point3f(ox,     oy,     0),  Vec3f( 0.01,  1,     1),    kleurmap[cube.right]),
        (Point3f(ox,     oy,     0),  Vec3f( 1,     0.01,  1),    kleurmap[cube.front]),
        (Point3f(ox,     oy,     0),  Vec3f( 1,     1,     0.01), kleurmap[cube.bottom]),
        (Point3f(ox + 1, oy + 1, 1),  Vec3f(-1,    -0.01, -1),    kleurmap[cube.back]),
        (Point3f(ox + 1, oy + 1, 1),  Vec3f(-1,    -1,    -0.01), kleurmap[cube.top]),
        (Point3f(ox + 1, oy + 1, 1),  Vec3f(-0.01, -1,    -1),    kleurmap[cube.left]),
    ]

    for (orig, grootte, kleur) in zijden
        hoekpunten = _rect_hoekpunten(orig, grootte)
        nieuwe_hoekpunten = Point3f[]
        if R !== nothing
            for v in hoekpunten
                # 1. coördinaten ophalen
                x = v[1]
                y = v[2]
                z = v[3]

                # 2. homogene vector maken
                hom = Vec4f(x, y, z, 1)

                # 3. rotatiematrix toepassen
                rot = R * hom

                # 4. terug naar 3D
                push!(nieuwe_hoekpunten, Point3f(rot[1], rot[2], rot[3]))
            end
            hoekpunten = nieuwe_hoekpunten
        end

        p = mesh!(ax, hoekpunten, BALK_FACES, color = kleur)
        push!(kubus_plots, p)
    end
end

teken_kubus!(state.col, state.row, state.kubus)

# Rotatiematrix

# Bouwt een 4×4 homogene matrix die punten roteert met hoek θ om een as,
# waarbij pivot het draaipunt is. Werkt in drie stappen:
#   1. Verschuif zodat pivot in de oorsprong ligt
#   2. Roteer via de Rodrigues-formule
#   3. Verschuif terug

"""Bouwt een 4×4 homogene rotatiematrix die punten roteert met hoek `θ` om een `as`,
waarbij `pivot` het draaipunt is. Door T_a en T_b kunnen we alle rotaties generaliseren 
rond een nieuwe oorsprong en hebben we maar 1 functie nodig."""
function _maak_rotatiematrix(as::Tuple, pivot::Tuple, θ::Float64)::Matrix{Float32}
    T_a = Matrix{Float32}(I, 4, 4) #rotatieas naar de oorsprong verplaatsen
    T_a[1, 4] = -Float32(pivot[1])
    T_a[2, 4] = -Float32(pivot[2])
    T_a[3, 4] = -Float32(pivot[3])

    ux, uy, uz = Float64.(as)
    n  = sqrt(ux^2 + uy^2 + uz^2)
    ux /= n;  uy /= n;  uz /= n

    c = cos(θ);  s = sin(θ);  t = 1.0 - c

    #R is een rotatiematrix rond de oorsprong
    R = Float32[
        t*ux*ux + c      t*ux*uy - s*uz   t*ux*uz + s*uy   0;
        t*ux*uy + s*uz   t*uy*uy + c      t*uy*uz - s*ux   0;
        t*ux*uz - s*uy   t*uy*uz + s*ux   t*uz*uz + c      0;
        0                0                0                1]

    T_b = Matrix{Float32}(I, 4, 4) #inverse van T_a en brengt ons dus zo terug naar het origineel punt
    T_b[1, 4] = Float32(pivot[1])
    T_b[2, 4] = Float32(pivot[2])
    T_b[3, 4] = Float32(pivot[3])

    return T_b * R * T_a
end



# Animatie
"""Toont een aantal frames waarbij de kubus geleidelijk 90° kantelt in `direction`.
`oude_kubus` is de oriëntatie vóór de zet `state.kubus` heeft na `move!()` al de
nieuwe oriëntatie, maar die mag visueel nog niet zichtbaar zijn tijdens de animatie."""
function animeer_rol!(oude_col::Int, oude_row::Int, direction::String, oude_kubus::Cube)
    as    = roll_axis(direction)
    pivot = roll_pivot(oude_col, oude_row, direction)

    for i in 1:ANIMATIE_STAP
        θ = (π / 2) * (i / ANIMATIE_STAP)
        R = _maak_rotatiematrix(as, pivot, θ)
        teken_kubus!(oude_col, oude_row, oude_kubus, R = R)
        sleep(1 / 200)
    end
end

"""Werkt bord en kubus bij op basis van de huidige spelstate. Wordt aangeroepen na elke zet, undo, redo, restart of load."""
function herlaad_scherm!()
    update_bord!()
    teken_kubus!(state.col, state.row, state.kubus)
end


# titel + moves
titel_bar = GridLayout()
achtergrond[1, 2] = titel_bar
Label(titel_bar[1, :], "CUBE PUZZLE", font = "New Times Roman", fontsize = 60, halign = :center, valign = :top, color = kleur)
move_counter = Label(titel_bar[2, 1], "Moves: 0", color = :white, fontsize = 30, halign = :center)

on(moves_obs) do m
    move_counter.text = "Moves: $m"
end

""" Congratulations label dat zichtbaar wordt bij winst met het aantal moves"""
congrats = Label(titel_bar[3, 1], "", color = :white, fontsize = 30, halign = :center, visible = false)

"""Toont de wintext met het aantal zetten als `gewonnen` true is, anders wordt die verborgen."""
function toon_win_status!(gewonnen::Bool)
    if gewonnen
        congrats.text      = "Won in $(state.moves) moves! Well played!"
        congrats.visible[] = true
    else
        congrats.visible[] = false
    end
end

# Highscores
Label(achtergrond[1, 1], "Highscores\n---------------",
      color = :white, fontsize = 20, halign = :center, valign = :bottom)

score_label = Label(achtergrond[2, 1], "No scores yet, keep playing!",
                    color = :white, fontsize = 14, halign = :center, valign = :top)

on(scores) do nieuw #scores is een array van aantal moves om te winnen
    if isempty(nieuw)
        return
    end
    gesorteerd = sort(nieuw)
    lijnen = []
for (i, s) in enumerate(gesorteerd)                  # geeft de index van de moves (i) terug, met de score(s)
    tekst = "#$(lpad(i, 2))  |  $(lpad(s, 3)) moves"
    push!(lijnen, tekst)
end
    score_label.text = join(lijnen, "\n")            # \n tussen elk element in lijnen, met op elke lijn dus een score
end

# quit bar
quit_bar = GridLayout()
achtergrond[3, 3] = quit_bar
quit_btn = Button(quit_bar[1, 1], label = "QUIT", buttoncolor = kleur, fontsize = 20, halign = :center)
Label(quit_bar[2, 1], "or press 'q' or 'Esc' to quit the game.",color = :white, fontsize = 12, halign = :center)

# menu bar
menu_bar = GridLayout()
achtergrond[3, 1] = menu_bar
menu_btn = Button(menu_bar[1, 1], label = "Menu", buttoncolor = kleur, fontsize = 20, halign = :center)
Label(menu_bar[2, 1], "Go back to the main menu", color = :white, fontsize = 12, halign = :center)
on(menu_btn.clicks) do _
    @async begin
        GLMakie.closeall()
        yield()
        include("UI1.jl")
    end
end


# action bar
button_bar  = GridLayout()
achtergrond[3, 2] = button_bar
restart_btn = Button(button_bar[1, 1], label = "Restart",  fontsize = 20, halign = :center)
undo_btn    = Button(button_bar[1, 2], label = "Undo",     fontsize = 20, halign = :center)
redo_btn    = Button(button_bar[1, 3], label = "Redo",     fontsize = 20, halign = :center)
newgame_btn = Button(button_bar[1, 4], label = "New Game", fontsize = 20, halign = :center)

save_bar = GridLayout()
achtergrond[2, 3] = save_bar
save_btn = Button(save_bar[1, 1], label = "Save", fontsize = 20, buttoncolor = kleur, halign = :center)
load_btn = Button(save_bar[2, 1], label = "Load", fontsize = 20, buttoncolor = kleur, halign = :center)

rowsize!(achtergrond.layout, 1, Relative(0.3))
rowsize!(achtergrond.layout, 2, Relative(0.5))
rowsize!(achtergrond.layout, 3, Relative(0.2))
colsize!(achtergrond.layout, 1, Relative(0.2))
colsize!(achtergrond.layout, 2, Relative(0.6))
colsize!(achtergrond.layout, 3, Relative(0.2))



# Toetsinput

on(events(achtergrond).keyboardbutton) do ev
    if ev.action != Keyboard.press
        return
    end

    if ev.key == Keyboard.a || ev.key == Keyboard.escape
        @async begin
            GLMakie.closeall()
            yield()
            include("UI3.jl")
        end
        return
    end

    if animatie_bezig[]
        return
    end

    direction = nothing
    if ev.key == Keyboard.right
        direction = "right"
    elseif ev.key == Keyboard.left
        direction = "left"
    elseif ev.key == Keyboard.down
        direction = "up"
    elseif ev.key == Keyboard.up
        direction = "down"
    end

    if direction === nothing
        return
    end

    oude_col   = state.col
    oude_row   = state.row
    # Sla de oriëntatie op vóór de zet, na move!() heeft state.kubus al de
    # nieuwe oriëntatie, maar de animatie heeft de oude nodig.
    oude_kubus = kopieer_state(state).kubus

    beweging = move!(state,grid ,direction) #checkt voor illegale move

    if beweging === nothing
        return
    end

    # Verwijder eventuele redo-stappen en voeg de nieuwe toestand toe.
    deleteat!(history, (history_idx[] + 1):length(history))
    push!(history, (kopieer_state(state), copy(grid)))
    history_idx[] = length(history)

    if ANIMATIE_AAN
        animatie_bezig[] = true # blokkeert inputs door tijdens de animatie op true te zetten
        @async begin # speel animatie assynchroon af zodat het scherm niet blokkeert (voert de animatie als aparte taak uit)
            animeer_rol!(oude_col, oude_row, direction, oude_kubus) #de move gebeurt nog met de state van voor je een move hebt gedaan
            herlaad_scherm!()
            animatie_bezig[] = false
        end
    
    end

    toon_win_status!(beweging === true)
end

# Knoppen
on(quit_btn.clicks) do _
    @async begin
        GLMakie.closeall()
        yield()
        include("UI3.jl")
    end
end
 
on(restart_btn.clicks) do _ # Dezelfde grid en startpositie maar een nieuwe poging
    animatie_bezig[]   = false
    congrats.visible[] = false

    state.kubus = kopieer_state(start_state).kubus
    state.row   = start_state.row
    state.col   = start_state.col
    state.moves = start_state.moves

    grid .= start_grid
    moves_obs[] = 0

    empty!(history)
    push!(history, (kopieer_state(state), copy(grid))) # 1 element
    history_idx[] = 1

    herlaad_scherm!()
end

on(newgame_btn.clicks) do _ # Helemaal nieuwe grid en startpositie
    animatie_bezig[]   = false
    congrats.visible[] = false

    grid .= maak_grid()
    nieuw = maak_startpositie(grid)

    state.kubus = nieuw.kubus
    state.row   = nieuw.row
    state.col   = nieuw.col
    state.moves = nieuw.moves

    start_grid .= grid
    start_state.kubus = kopieer_state(state).kubus  # start_state wordt opgeslagen zodat we bij restart dezelfde startpositie hebben, ook als we een nieuw spel beginnen
    start_state.row   = state.row
    start_state.col   = state.col
    start_state.moves = state.moves

    moves_obs[] = 0

    empty!(history)
    push!(history, (kopieer_state(state), copy(grid)))
    history_idx[] = 1

    herlaad_scherm!()
end

on(undo_btn.clicks) do _
    if history_idx[] <= 1
        return
    end

    animatie_bezig[]   = false
    congrats.visible[] = false

    history_idx[] -= 1
    s, g = history[history_idx[]] #

    state.kubus = s.kubus
    state.row   = s.row
    state.col   = s.col
    state.moves = s.moves

    grid .= g # elk element in grid wordt gelijk aan g
    moves_obs[] = state.moves

    herlaad_scherm!()
    toon_win_status!(win_check(state))
end

on(redo_btn.clicks) do _
    if history_idx[] >= length(history)
        return
    end

    animatie_bezig[]   = false
    congrats.visible[] = false

    history_idx[] += 1
    s, g = history[history_idx[]]

    state.kubus = s.kubus  # zelfde renering als bij undo, we moeten kubus terugzeten naar de state van de vorige index
    state.row   = s.row
    state.col   = s.col
    state.moves = s.moves

    grid .= g
    moves_obs[] = state.moves

    herlaad_scherm!()
    toon_win_status!(win_check(state))
end

# Save / Load
"""Slaat `state`, `grid` en `scores` op in een binair bestand via `serialize`."""
function save_game(filename, state, grid, scores)
    open(filename, "w") do io   # "w" betekent write mode dus opent of maakt bestand om in op te slaan
        serialize(io, (state, grid, scores[]))
    end
end

"""Laadt een eerder opgeslagen spelstand en geeft `(state, grid, scores)` terug."""
function load_game(filename)
    open(filename, "r") do io   # "r" betekent read mode en leest het geopende bestand
        return deserialize(io)
    end
end

on(save_btn.clicks) do _
    save_game("savegame.bin", state, grid, scores)
end

on(load_btn.clicks) do _
    try
        state_l, grid_l, scores_l = load_game("savegame.bin")

        if size(grid_l) != size(grid)
            return
        end

        state.kubus = state_l.kubus
        state.row   = state_l.row
        state.col   = state_l.col
        state.moves = state_l.moves

        grid .= grid_l

        moves_obs[] = state.moves
        scores[]    = scores_l

        herlaad_scherm!()
        toon_win_status!(win_check(state))
    catch
        return
    end
end



#############
#   BOT     #
#############

bot_btn = Button(achtergrond[1,3], label = "SOLVE GAME", fontsize = 20, valign = :bottom, buttoncolor = kleur )
on(bot_btn.clicks) do bot_lost_op

    if grid_size != 4
        return
    end
   @async begin
        bot_opl(state, grid)
        herlaad_scherm!()
        toon_win_status!(true)
    end
end


# Display
display(achtergrond)