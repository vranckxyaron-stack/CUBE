using GLMakie
using FileIO, ImageIO, Images

# Gebruik de gekozen themakleur als die beschikbaar is, anders groen
if isdefined(Main, :gekozen_kleur)
    kleur = Main.gekozen_kleur[]
else
    kleur = :green
end

fig = Figure(size = (1200, 800), backgroundcolor = :black)

Label(fig[1, 1], "Thank you for playing our Cube game!",
      font = "New Times Roman", fontsize = 60,
      color = kleur, halign = :center)

Label(fig[2, 1], "Remake from: Cube from Simon Tatham's Portable Puzzle Collection",
      font = "New Times Roman", fontsize = 40,
      color = :white, halign = :center)

Label(fig[3, 1], "By: Mats Verlinden, Dries Ramakers & Yaron Vranckx",
      font = "New Times Roman", fontsize = 40,
      color = :white, halign = :center)

display(fig)
sleep(5)
GLMakie.closeall()
