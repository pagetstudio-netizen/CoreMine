// Point de démarrage Phusion Passenger (Plesk) pour CoreMine (API + Flutter Web)
import("./index.mjs").catch((err) => {
  console.error("Failed to start CoreMine server:", err);
  process.exit(1);
});
