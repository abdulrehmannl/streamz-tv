from PIL import Image

logo = Image.open("assets/images/logo_icon.png").convert("RGBA")

banner = Image.new("RGBA", (320, 180), (10, 10, 10, 255))

logo_size = 130
logo = logo.resize((logo_size, logo_size), Image.LANCZOS)

x = (320 - logo_size) // 2
y = (180 - logo_size) // 2
banner.paste(logo, (x, y), logo)

banner = banner.convert("RGB")
banner.save("android/app/src/main/res/drawable-xhdpi/tv_banner.png")
print("Done! tv_banner.png created.")