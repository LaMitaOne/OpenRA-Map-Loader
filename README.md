# OpenRA-Map-Loader v1.0
A standalone Delphi unit for discovering and loading OpenRA maps without external sprite assets. The repository includes the Delphi project files and a prebuilt .exe of a minimal VCL sample viewer showing that the loader works and how to wire it up.   
              
[![Ask DeepWiki](https://deepwiki.com/badge.svg)](https://deepwiki.com/LaMitaOne/OpenRA-Map-Loader)    

<img height="500" alt="Unbenannt" src="https://github.com/user-attachments/assets/b1d0466f-8cf4-4e8a-814a-79d7d78d414b" />
   
• Official openRA project website: https://www.openra.net/   
• Community maps (.oramap): https://resource.openra.net/maps/  
   
**Features:** 
  
• Map discovery: Scans a chosen folder for packed .oramap ZIP archives and unpacked map directories containing map.yaml and map.bin, sorted case-insensitively by entry name.   
• Metadata parsing: Reads UTF-8 map.yaml data for title, tileset (uppercased), grid dimensions, playable bounds (falling back to full map size when omitted), and actors (lowercased type and cell coordinates).   
• Binary tile decoding: Validates and decodes map.bin (format 0x02, 21-byte header) into column-major 3-byte tile entries (UInt16 TileID and Byte TileIndex).   
• Included sample viewer: Lists discovered maps, shows parsed metadata and up to 50 actors in a memo, renders an integer-scaled deterministic color preview with yellow bounds and red actor markers, and displays live cell details on hover.   
