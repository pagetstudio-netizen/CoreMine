import { Router, type IRouter } from "express";
import healthRouter from "./health";
import authRouter from "./auth";
import restRouter from "./rest";
import rpcRouter from "./rpc";
import ppayRouter from "./ppay";

const router: IRouter = Router();

router.use(healthRouter);
router.use(authRouter);
router.use(ppayRouter);
router.use(rpcRouter);
router.use(restRouter);

export default router;
