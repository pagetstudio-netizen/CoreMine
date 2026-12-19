import { Router, type IRouter } from "express";
import healthRouter from "./health";
import authRouter from "./auth";
import restRouter from "./rest";
import rpcRouter from "./rpc";

const router: IRouter = Router();

router.use(healthRouter);
router.use(authRouter);
router.use(rpcRouter);
router.use(restRouter);

export default router;
