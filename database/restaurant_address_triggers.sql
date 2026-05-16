-- Supabase/Postgres trigger to enforce canonical address fields and populate PostGIS geometry
-- Run this in your Supabase SQL editor (or psql) to add validation and geom sync.

-- Assumptions:
-- - Restaurants table is named "restaurants" and has columns: id, lat, lon, country (text), updated_at
-- - There is a PostGIS extension enabled in the database (CREATE EXTENSION IF NOT EXISTS postgis;)
-- - You may need to adapt column names to match your schema (e.g. "latitude", "longitude")

BEGIN;

-- 1) Function to validate and normalize address inputs
CREATE OR REPLACE FUNCTION public.normalize_address_fields()
RETURNS TRIGGER AS $$
BEGIN
  -- Normalize country to ISO-3166-1 alpha-2 upper-case if present
  IF (NEW.country IS NOT NULL) THEN
    NEW.country := upper(trim(NEW.country));
    -- If length isn't 2, reject the change — use a clear error message
    IF length(NEW.country) <> 2 THEN
      RAISE EXCEPTION 'country must be stored as ISO-3166-1 alpha-2 (2 characters)';
    END IF;
  END IF;

  -- Trim whitespace for common text fields
  IF (NEW.address IS NOT NULL) THEN
    NEW.address := btrim(NEW.address);
  END IF;
  IF (NEW.city IS NOT NULL) THEN
    NEW.city := btrim(NEW.city);
  END IF;
  IF (NEW.state IS NOT NULL) THEN
    NEW.state := btrim(NEW.state);
  END IF;

  -- If lat/lon present and valid, populate geom column (assumes 'geom' column of type geometry(Point,4326))
  IF (NEW.lat IS NOT NULL AND NEW.lon IS NOT NULL) THEN
    IF NEW.lat < -90 OR NEW.lat > 90 OR NEW.lon < -180 OR NEW.lon > 180 THEN
      RAISE EXCEPTION 'latitude/longitude values are out of range';
    END IF;
    BEGIN
      NEW.geom := ST_SetSRID(ST_MakePoint(NEW.lon::double precision, NEW.lat::double precision), 4326);
    EXCEPTION WHEN others THEN
      RAISE EXCEPTION 'failed to set geom from lat/lon: %', SQLERRM;
    END;
  END IF;

  -- Update timestamp
  NEW.updated_at := now();

  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 2) Attach the trigger to restaurants table
DROP TRIGGER IF EXISTS trg_normalize_address ON public.restaurants;
CREATE TRIGGER trg_normalize_address
BEFORE INSERT OR UPDATE ON public.restaurants
FOR EACH ROW
EXECUTE FUNCTION public.normalize_address_fields();

COMMIT;
