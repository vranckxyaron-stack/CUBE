using GLMakie
using FileIO, ImageIO, Images

fig = Figure(size = (1200, 800), backgroundcolor = :black)
# Figure(; size = (width, height)). Construeert een nieuw GLMakie figuur (venster)

rules = """
Rules:


Roll the cube around the grid,
picking up the colored squares on its faces.
Try to get all the blue squares on to the
object at the same time, in as few moves as possible.

Use the arrow keys to roll the cube.
After every roll, the grid square and cube face that you
brought into contact swap their colours,
so that a non-colored cube face can pick up a colored square.
A colored cube face rolled on to a 
empty square puts it down again on the grid.

The cube can only be rolled on to an adjacent square.

You can quit the game at any time by pressing 'q' or 'escape'.
"""

# Titel
Label(fig[1, 2], "CUBE GAME",
      color = :white, font = "Times New Roman",
      fontsize = 60, halign = :center) #geeft tekst weer in het figuur, met de opgegeven eigenschappen

# Spelregels
Label(fig[2, 1], rules,
      color = :white, fontsize = 14, halign = :right, valign = :center)


# Logo
POL_path = joinpath(@__DIR__, "logo_180POL.jpeg")        # Zorgt ervoor dat het pad naar het logo correct is, waar het script ook wordt uitgevoerd
POL      = load(POL_path)                                # Laadt de afbeelding van het logo in
img1_rot = rotr90(POL)                                   # Draait de afbeelding 90 graden met de klok mee
ax_logo  = GLMakie.Axis(fig[2, 2],aspect = DataAspect()) # Maakt een as aan, en zorgt ervoor dat de afbeelding op schaal blijft
image!(ax_logo, img1_rot)                                # Plaatst de afbeelding op de as, '!' zorgt ervoor dat je geen nieuwe scene maakt
hidedecorations!(ax_logo)                                # Verbergt de assen,ticks, labels en gridlijnen

# Start-knop
start_grid_layout = GridLayout()# Maakt een nieuwe layout aan binnen de fig layour voor de startknop
fig[3, 2] = start_grid_layout
start_btn = Button(start_grid_layout[2, 1],
                   label = "START GAME", font = "Times New Roman",
                   fontsize = 40, halign = :center,
                   buttoncolor = :green, labelcolor = :white,
                   strokecolor = :transparent) # Maakt een startknop aan

on(start_btn.clicks) do _ #observable dat reageert op klikken van de startknop
    @async begin #start een asynchrone taak, zodat de UI kan blijven reageren terwijl het spel wordt geladen
        GLMakie.closeall() # Sluit alle open GLMakie vensters
        yield()   # laat UI reageren voordat spel start
        include("UI2.jl")   # ← verwijst naar de nieuwe, snelle versie
    end
end

# Kleurkeuze
gekozen_kleur = Observable(:green) # standaard groen, maar kan worden aangepast door de gebruiker via de knoppen

kleur_grid = GridLayout(halign = :left, valign = :center)
fig[2, 3]  = kleur_grid

Label(kleur_grid[1, 1], "Choose themecolor:",
      color = :white, fontsize = 18, halign = :center)

kleuren    = [:green, :red, :blue, :orange, :purple, :yellow]                           #verschillende opties van kleuren
kleur_namen = [" Green ", "   Red   ", "  Blue   ", "Orange", " Purple ", "Yellow "]    #namen van de kleuren
kleur_btns = []                                                                         # om de knoppen op te slaan, zodat we ze later kunnen aanpassen (om aan te geven welke kleur is geselecteerd)

for (i, (k, naam)) in enumerate(zip(kleuren, kleur_namen))                              # zip() voegt de twee arrays samen, enumerate() geeft zowel de index als de waarde van elke kleur en naam
    btn = Button(kleur_grid[i + 1, 1], label = naam,                                    # maakt een knop aan voor elke kleur, met de bijbehorende naam
                 buttoncolor = k, labelcolor = :white,                                  #de kleur van de knop is de kleur die het vertegenwoordigt
                 fontsize = 16, halign = :center) 
    push!(kleur_btns, btn)                                                              #slaat de knop op in de kleur_btns array

    on(btn.clicks) do _
        gekozen_kleur[] = k
        for (j, b) in enumerate(kleur_btns)
            b.strokecolor = kleuren[j] == k ? :white : :transparent                     #stelt de randkleur van de knoppen in, zodat de geselecteerde kleur een witte rand krijgt en de rest geen rand
            b.strokewidth = kleuren[j] == k ? 3 : 0                                     #stelt de dikte van de rand in, zodat de geselecteerde kleur een dikkere rand krijgt en de rest geen rand
        end
    end
end

gekozen_label = Label(kleur_grid[8, 1], "Selected: green",
                      color = :white, fontsize = 14, halign = :center)
on(gekozen_kleur) do k
    gekozen_label.text = "Selected: $k"                                                 #werkt het label bij om de naam van de geselecteerde kleur weer te geven wanneer deze verandert
end

# Gridgrootte-keuze
gridsize_grid  = GridLayout(halign = :left, valign = :center)
fig[3, 3]      = gridsize_grid

Label(gridsize_grid[1, 1:3], "Grid size (4-8):",
      color = :white, fontsize = 14, halign = :right)

gekozen_gridsize = Observable(4)                                            # standaard 4×4

min_btn       = Button(gridsize_grid[2, 1], label = "-",
                       buttoncolor = :green, labelcolor = :white,
                       fontsize = 20, halign = :right)
gridsize_label = Label(gridsize_grid[2, 2], "4",
                       color = :white, fontsize = 20, halign = :right)
plus_btn       = Button(gridsize_grid[2, 3], label = "+",
                        buttoncolor = :green, labelcolor = :white,
                        fontsize = 20, halign = :right)

on(min_btn.clicks) do _                                                     # als op '-' wordt geklikt
    if gekozen_gridsize[] > 4                                               #controle of de gridgrootte niet kleiner wordt dan 4
        gekozen_gridsize[] -= 1                                             #verlaagt de gridgrootte met 1
        gridsize_label.text = "$(gekozen_gridsize[])"                       #werkt het label bij om de nieuwe gridgrootte weer te geven
    end
end

on(plus_btn.clicks) do _
    if gekozen_gridsize[] < 8 #controle of de gridgrootte niet groter wordt dan 8
        gekozen_gridsize[] += 1 #verhoogt de gridgrootte met 1
        gridsize_label.text = "$(gekozen_gridsize[])" #werkt het label bij om de nieuwe gridgrootte weer te geven
    end
end

# Layout

rowgap!(fig.layout, 4) #stelt de verticale ruimte tussen rijen in (in pixels)
colgap!(fig.layout, 2) #stelt de horizontale ruimte tussen kolommen in (in pixels)
rowsize!(fig.layout, 1, Relative(0.2))#stelt de hoogte van de eerste rij in
rowsize!(fig.layout, 2, Relative(0.6))#stelt de hoogte van de tweede rij in
rowsize!(fig.layout, 3, Relative(0.2))#stelt de hoogte van de derde rij in
colsize!(fig.layout, 1, Relative(0.4))#stelt de breedte van de eerste kolom in
colsize!(fig.layout, 2, Relative(0.5))#stelt de breedte van de tweede kolom in
colsize!(fig.layout, 3, Relative(0.4))#stelt de breedte van de derde kolom in

display(fig) # Start het figuur op

# Escape/Q → ga naar eindscherm
on(events(fig).keyboardbutton) do ev #luistert naar toetsenbordgebeurtenissen in het figuur, en voert de volgende code uit wanneer een toets wordt ingedrukt
    ev.action != Keyboard.press && return # Als het GEEN "press" event is --> stopt direct
    if ev.key == Keyboard.a || ev.key == Keyboard.escape #controleert of de ingedrukte toets 'a' of 'escape' is
        @async begin
            GLMakie.closeall()
            yield() # wacht tot het sluiten van alle vensters is voltooid, geeft controle terug aan UI
            include("UI3.jl") # opent het volgende UI-bestand
        end
    end
end
