import json
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

source, destination = sys.argv[1:3]
root = ET.parse(source).getroot()
nodes = {}
for node in root.findall('node'):
    nodes[node.attrib['id']] = [float(node.attrib['lon']), float(node.attrib['lat'])]
features = []
poi_keys = {'amenity', 'shop', 'tourism'}
for node in root.findall('node'):
    tags = {tag.attrib['k']: tag.attrib['v'] for tag in node.findall('tag')}
    if poi_keys.intersection(tags):
        features.append({'type':'Feature','properties':tags,'geometry':{'type':'Point','coordinates':[float(node.attrib['lon']),float(node.attrib['lat'])]}})
for way in root.findall('way'):
    tags = {tag.attrib['k']: tag.attrib['v'] for tag in way.findall('tag')}
    coords = [nodes[ref.attrib['ref']] for ref in way.findall('nd') if ref.attrib['ref'] in nodes]
    if len(coords) < 2:
        continue
    if 'highway' in tags:
        features.append({'type':'Feature','properties':tags,'geometry':{'type':'LineString','coordinates':coords}})
    if 'building' in tags and len(coords) >= 4 and coords[0] == coords[-1]:
        features.append({'type':'Feature','properties':tags,'geometry':{'type':'Polygon','coordinates':[coords]}})
    if poi_keys.intersection(tags):
        mid = coords[len(coords)//2]
        features.append({'type':'Feature','properties':tags,'geometry':{'type':'Point','coordinates':mid}})
Path(destination).write_text(json.dumps({'type':'FeatureCollection','features':features},ensure_ascii=False),encoding='utf-8')
print('Converted OSM features:',len(features))
if len(features) < 20:
    raise SystemExit('OSM extract is too small for a city map')
