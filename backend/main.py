from fastapi import FastAPI, UploadFile, File, HTTPException
from extraction import extract_gps_metadata

app = FastAPI()

@app.post("/extract-location")
async def extract_location(file: UploadFile = File(...)):
    image = await file.read()
    location = extract_gps_metadata(image)
    
    if location is None:
        raise HTTPException(status_code=400, detail="No GPS metadata found in the image.")
    
    return location