import { Router, type IRouter } from "express";
import { optionalAuth } from "../middlewares/auth";
import { RpcError } from "../lib/rpc-utils";
import { walletRpcHandlers } from "../lib/rpc-wallet";

const router: IRouter = Router();
router.use(optionalAuth);

router.post("/rest/v1/rpc/:name", async (req, res, next) => {
  try {
    const handler = walletRpcHandlers[req.params.name];
    if (!handler) {
      res.status(404).json({
        code: "PGRST202",
        message: `Function ${req.params.name} is not available`,
      });
      return;
    }
    const result = await handler(
      req.body && typeof req.body === "object" ? req.body : {},
      req.authUser,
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
