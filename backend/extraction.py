from PIL import Image
from PIL.ExifTags import GPSTAGS
from io import BytesIO

# Function to convert GPS coordinates from degrees, minutes, seconds to decimal degrees
def convert_to_degrees(value):
    degrees = float(value[0])
    minutes = float(value[1])
    seconds = float(value[2])

    return degrees + (minutes / 60.0) + (seconds / 3600.0)

# Function to extract GPS metadata from an image file
def extract_gps_metadata(image_path):
    img = Image.open(BytesIO(image_path))
    exif_data = img.getexif()
    gps_info = exif_data.get(34853)  # 34853 is the tag for GPSInfo in EXIF data

    # If GPSInfo is not present, return None
    if not gps_info:
        return None
    
    # Convert GPSInfo to a dictionary
    gps_data = {
        GPSTAGS.get(key, key): value
        for key, value in gps_info.items()
    }

    # Extract latitude and longitude from GPS data along with the compass direction
    latitude = gps_data.get('GPSLatitude')
    latitude_ref = gps_data.get('GPSLatitudeRef')
    longitude = gps_data.get('GPSLongitude')
    longitude_ref = gps_data.get('GPSLongitudeRef')

    # If any of the required GPS data is missing, return None
    if not latitude or not longitude or not latitude_ref or not longitude_ref:
        return None
    
    # Convert latitude and longitude to decimal degrees
    lat_deg = convert_to_degrees(latitude)
    long_deg = convert_to_degrees(longitude)

    # Adjust the sign of the latitude and longitude based on the compass direction
    if latitude_ref == 'S':
        lat_deg = -lat_deg

    if longitude_ref == 'W':
        long_deg = -long_deg

    # Return the extracted GPS metadata as a dictionary
    return {
        'latitude': lat_deg,
        'longitude': long_deg
    }