
import time, json, random, argparse, requests

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--api', required=True, help='CrowdApiUrl (from outputs)')
    ap.add_argument('--event-id', default='DEMO-2025-01')
    ap.add_argument('--rate', type=int, default=20, help='events per minute')
    args = ap.parse_args()

    interval = 60.0 / max(args.rate,1)
    zones = ['Z-CENTER','Z-EAST','Z-WEST','Z-NORTH','Z-SOUTH']
    while True:
        z = random.choice(zones)
        delta = random.choice([+1, -1, +1, +1, +1])  # bias to inflow
        payload = {"event_id": args.event_id, "zone_id": z, "delta": delta}
        try:
            r = requests.post(args.api + 'ingest', json=payload, timeout=5)
            print(r.status_code, r.text)
        except Exception as e:
            print('error', e)
        time.sleep(interval)

if __name__ == '__main__':
    main()
