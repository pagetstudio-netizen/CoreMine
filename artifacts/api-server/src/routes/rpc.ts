import { Router, type IRouter } from "express";
import { optionalAuth } from "../middlewares/auth";
import { accountRateLimit, clientIp } from "../middlewares/traffic-security";
import { RpcError } from "../lib/rpc-utils";
import { walletRpcHandlers } from "../lib/rpc-wallet";
import { adminRpcHandlers } from "../lib/rpc-admin";
import { communityRpcHandlers } from "../lib/rpc-community";
import { catalogRpcHandlers } from "../lib/rpc-catalog";
import { ppayAdminRpcHandlers } from "../lib/rpc-ppay";

type RpcHandlerFn = (
  args: Record<string, unknown>,
  user: Parameters<typeof walletRpcHandlers.initialize_profile>[1],
  ipAddress?: string | null,
) => Promise<unknown>;

const rpcHandlers: Record<string, RpcHandlerFn> = {
  ...walletRpcHandlers,
  ...adminRpcHandlers,
  ...communityRpcHandlers,
  ...catalogRpcHandlers,
  ...ppayAdminRpcHandlers,
};

const publicRpcNames = new Set([
  "is_valid_invitation_code",
  "list_active_countries",
  "support_contact_config",
]);

const router: IRouter = Router();
router.use(optionalAuth);
router.use(accountRateLimit);

router.post("/rest/v1/rpc/:name", async (req, res, next) => {
  try {
    const handler = rpcHandlers[req.params.name];
    if (!handler) {
      res.status(404).json({
        code: "PGRST202",
        message: `Function ${req.params.name} is not available`,
      });
      return;
    }
    if (!publicRpcNames.has(req.params.name) && !req.authUser) {
      res.status(401).json({
        code: "PGRST301",
        details: null,
        hint: null,
        message: "Authentication required",
      });
      return;
    }
    const result = await handler(
      req.body && typeof req.body === "object" ? req.body : {},
      req.authUser,
      clientIp(req),
    );
    res.json(result);
  } catch (error) {
    if (error instanceof RpcError) {
      res.status(error.status).json({
        code: error.code,
        details: null,
        hint: null,
        message: error.message,
      });
      return;
    }
    next(error);
  }
});

export default router;
